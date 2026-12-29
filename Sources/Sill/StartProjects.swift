import AppKit
import Carbon
import Combine
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Model

/// A global keyboard shortcut, stored in Carbon terms (what
/// RegisterEventHotKey wants) plus a ready-made label like "⌃⌥1".
struct StartHotkey: Codable, Equatable {
    var keyCode: UInt32
    var carbonModifiers: UInt32
    var display: String

    init?(event: NSEvent) {
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        // Shift alone would steal ordinary typing (e.g. capital letters).
        guard !flags.intersection([.command, .option, .control]).isEmpty else { return nil }
        var carbon: UInt32 = 0
        var label = ""
        if flags.contains(.control) { carbon |= UInt32(controlKey); label += "⌃" }
        if flags.contains(.option) { carbon |= UInt32(optionKey); label += "⌥" }
        if flags.contains(.shift) { carbon |= UInt32(shiftKey); label += "⇧" }
        if flags.contains(.command) { carbon |= UInt32(cmdKey); label += "⌘" }
        keyCode = UInt32(event.keyCode)
        carbonModifiers = carbon
        display = label + Self.keyName(event)
    }

    private static let specialKeys: [UInt16: String] = [
        49: "Space", 36: "↩", 48: "⇥", 51: "⌫", 53: "⎋",
        123: "←", 124: "→", 125: "↓", 126: "↑",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6",
        98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
    ]

    private static func keyName(_ event: NSEvent) -> String {
        if let name = specialKeys[event.keyCode] { return name }
        let chars = event.charactersIgnoringModifiers ?? ""
        return chars.isEmpty ? "Key \(event.keyCode)" : chars.uppercased()
    }
}

/// One "Start" setup: everything a piece of work needs, opened by one
/// shortcut.
struct StartProject: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    /// Full paths to .app bundles.
    var apps: [String] = []
    /// One per line as typed; blank lines are skipped when starting.
    var urls: [String] = []
    var hotkey: StartHotkey?
}

// MARK: - Store + launching

final class StartProjects: ObservableObject {
    static let shared = StartProjects()

    @Published var projects: [StartProject] {
        didSet {
            save()
            if projects.map(\.hotkey) != oldValue.map(\.hotkey) {
                HotkeyCenter.shared.update(projects)
            }
        }
    }

    /// Set by the app delegate so the island can show a "Started" tick.
    var onStarted: ((StartProject) -> Void)?

    private static let key = "sillSetting.startProjects"

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode([StartProject].self, from: data) {
            projects = saved
        } else {
            projects = []
        }
    }

    /// Registers the saved shortcuts. Call once at launch.
    func activate() {
        HotkeyCenter.shared.onPressed = { [weak self] id in
            guard let self, let project = self.projects.first(where: { $0.id == id }) else { return }
            self.launch(project)
        }
        HotkeyCenter.shared.update(projects)
    }

    private func save() {
        if let data = try? JSONEncoder().encode(projects) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }

    /// Apps first, then websites, so the browser ends up in front.
    func launch(_ project: StartProject) {
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        for path in project.apps {
            guard FileManager.default.fileExists(atPath: path) else {
                Log.debug("start: app missing at \(path)")
                continue
            }
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: config) { _, error in
                if let error { Log.debug("start: couldn't open \(path): \(error)") }
            }
        }
        for url in Self.websiteURLs(project.urls) {
            NSWorkspace.shared.open(url)
        }
        onStarted?(project)
    }

    /// Trims each line, skips blanks, adds https:// when no scheme is typed.
    static func websiteURLs(_ lines: [String]) -> [URL] {
        lines.compactMap { line in
            let text = line.trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty else { return nil }
            return URL(string: text.contains("://") ? text : "https://" + text)
        }
    }

    func addProject() -> UUID {
        let project = StartProject(name: L("Project %ld", projects.count + 1))
        projects.append(project)
        return project.id
    }

    func remove(_ id: UUID) {
        projects.removeAll { $0.id == id }
    }

    /// Assigns a shortcut, taking it away from any other project that had it.
    func setHotkey(_ hotkey: StartHotkey?, for id: UUID) {
        var updated = projects
        for index in updated.indices {
            if updated[index].id == id {
                updated[index].hotkey = hotkey
            } else if let hotkey, updated[index].hotkey == hotkey {
                updated[index].hotkey = nil
            }
        }
        projects = updated
    }
}

// MARK: - Global hotkeys (Carbon)

/// System-wide shortcuts through Carbon's RegisterEventHotKey — the standard
/// way Mac apps do this. Needs no Accessibility or Input Monitoring
/// permission, and only ever sees the exact combos registered here.
final class HotkeyCenter: ObservableObject {
    static let shared = HotkeyCenter()

    /// Projects whose shortcut macOS refused (another app already owns it).
    @Published private(set) var failed: Set<UUID> = []

    var onPressed: ((UUID) -> Void)?

    private var refs: [EventHotKeyRef] = []
    private var idsByNumber: [UInt32: UUID] = [:]
    private var handlerInstalled = false
    private var suspended = false
    private var latest: [StartProject] = []
    private static let signature: OSType = 0x5349_4C4C // "SILL"

    func update(_ projects: [StartProject]) {
        latest = projects
        guard !suspended else { return }
        installHandlerIfNeeded()
        unregisterAll()
        var failures = Set<UUID>()
        var number: UInt32 = 1
        for project in projects {
            guard let hotkey = project.hotkey else { continue }
            var ref: EventHotKeyRef?
            let hotKeyID = EventHotKeyID(signature: Self.signature, id: number)
            let status = RegisterEventHotKey(hotkey.keyCode, hotkey.carbonModifiers, hotKeyID,
                                             GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref {
                refs.append(ref)
                idsByNumber[number] = project.id
            } else {
                Log.debug("start: hotkey \(hotkey.display) refused (\(status))")
                failures.insert(project.id)
            }
            number += 1
        }
        failed = failures
    }

    /// While recording a new shortcut in Settings, so pressing an existing
    /// one doesn't launch its project.
    func suspend() {
        suspended = true
        unregisterAll()
    }

    func resume() {
        suspended = false
        update(latest)
    }

    private func unregisterAll() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs.removeAll()
        idsByNumber.removeAll()
    }

    fileprivate func pressed(_ number: UInt32) {
        guard let id = idsByNumber[number] else { return }
        onPressed?(id)
    }

    private func installHandlerIfNeeded() {
        guard !handlerInstalled else { return }
        handlerInstalled = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                 eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ -> OSStatus in
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(event,
                                           EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID),
                                           nil,
                                           MemoryLayout<EventHotKeyID>.size,
                                           nil,
                                           &hotKeyID)
            guard status == noErr, hotKeyID.signature == HotkeyCenter.signature else { return status }
            DispatchQueue.main.async { HotkeyCenter.shared.pressed(hotKeyID.id) }
            return noErr
        }, 1, &spec, nil, nil)
    }
}

// MARK: - Settings tab

struct StartSettingsView: View {
    @ObservedObject private var store = StartProjects.shared
    @ObservedObject private var hotkeys = HotkeyCenter.shared
    @State private var selection: UUID?
    @State private var recording = false
    @State private var keyMonitor: Any?

    var body: some View {
        Form {
            Section {
                HStack {
                    Picker("Project", selection: $selection) {
                        if store.projects.isEmpty {
                            Text("None yet").tag(UUID?.none)
                        }
                        ForEach(store.projects) { project in
                            Text(project.name.isEmpty ? L("Untitled") : project.name).tag(UUID?.some(project.id))
                        }
                    }
                    Button {
                        selection = store.addProject()
                    } label: { Image(systemName: "plus") }
                    Button {
                        if let selection { store.remove(selection) }
                        selection = store.projects.first?.id
                    } label: { Image(systemName: "minus") }
                    .disabled(selection == nil)
                }
            } header: {
                Text("Start")
            } footer: {
                Text("Each project gets its own shortcut that works in any app. Pressing it opens the project's apps, then its websites in your default browser, and the island shows a tick.")
            }

            if let project = store.projects.first(where: { $0.id == selection }) {
                let id = project.id
                let binding = projectBinding(id)
                Section {
                    TextField("Name", text: binding.name)
                    HStack {
                        Text("Shortcut")
                        Spacer()
                        if recording {
                            Text("Press keys… (Esc cancels, ⌫ clears)")
                                .foregroundStyle(.secondary)
                        } else {
                            Text(project.hotkey?.display ?? L("None"))
                                .monospaced()
                                .foregroundStyle(hotkeys.failed.contains(id) ? Color.red : Color.primary)
                        }
                        Button(recording ? L("Cancel") : L("Record")) {
                            recording ? stopRecording() : startRecording(id)
                        }
                        .controlSize(.small)
                    }
                    if hotkeys.failed.contains(id) {
                        Text("macOS refused this shortcut — another app already uses it. Record a different one.")
                            .font(.caption)
                            .foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } header: {
                    Text("Project")
                }

                Section {
                    ForEach(project.apps, id: \.self) { path in
                        HStack(spacing: 8) {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                                .resizable()
                                .frame(width: 18, height: 18)
                            Text(appName(path))
                            if !FileManager.default.fileExists(atPath: path) {
                                Text("missing").font(.caption).foregroundStyle(.red)
                            }
                            Spacer()
                            Button {
                                binding.wrappedValue.apps.removeAll { $0 == path }
                            } label: { Image(systemName: "xmark.circle.fill") }
                            .buttonStyle(.borderless)
                            .foregroundStyle(.secondary)
                        }
                    }
                    Button("Add Apps…") { addApps(id) }
                        .controlSize(.small)
                } header: {
                    Text("Apps")
                }

                Section {
                    TextEditor(text: urlBinding(binding))
                        .font(.system(size: 12))
                        .frame(height: 80)
                        .scrollContentBackground(.hidden)
                } header: {
                    Text("Websites")
                } footer: {
                    Text("One per line, e.g. wikipedia.org or https://docs.google.com")
                }

                Section {
                    Button("Start Now") { store.launch(project) }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            if selection == nil { selection = store.projects.first?.id }
        }
        .onDisappear { stopRecording() }
    }

    private func appName(_ path: String) -> String {
        let name = FileManager.default.displayName(atPath: path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }

    /// Reads/writes a project by id, so a removed project can never leave a
    /// stale array index behind in a field that's still on screen.
    private func projectBinding(_ id: UUID) -> Binding<StartProject> {
        Binding(
            get: { store.projects.first(where: { $0.id == id }) ?? StartProject(id: id, name: "") },
            set: { updated in
                guard let index = store.projects.firstIndex(where: { $0.id == id }) else { return }
                store.projects[index] = updated
            }
        )
    }

    /// Keeps blank lines while typing (so Return works); launching skips them.
    private func urlBinding(_ project: Binding<StartProject>) -> Binding<String> {
        Binding(
            get: { project.wrappedValue.urls.joined(separator: "\n") },
            set: { text in
                project.wrappedValue.urls = text
                    .split(separator: "\n", omittingEmptySubsequences: false)
                    .map(String.init)
            }
        )
    }

    private func addApps(_ id: UUID) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = L("Add")
        guard panel.runModal() == .OK,
              let index = store.projects.firstIndex(where: { $0.id == id }) else { return }
        for url in panel.urls where !store.projects[index].apps.contains(url.path) {
            store.projects[index].apps.append(url.path)
        }
    }

    private func startRecording(_ id: UUID) {
        stopRecording()
        recording = true
        HotkeyCenter.shared.suspend()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            switch event.keyCode {
            case 53: // Esc
                stopRecording()
            case 51, 117: // Delete / Forward Delete
                store.setHotkey(nil, for: id)
                stopRecording()
            default:
                if let hotkey = StartHotkey(event: event) {
                    store.setHotkey(hotkey, for: id)
                    stopRecording()
                } else {
                    NSSound.beep() // needs ⌃, ⌥ or ⌘
                }
            }
            return nil
        }
    }

    private func stopRecording() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        if recording {
            recording = false
            HotkeyCenter.shared.resume()
        }
    }
}
