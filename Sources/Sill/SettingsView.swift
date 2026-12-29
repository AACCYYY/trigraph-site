import SwiftUI

/// Sill's Settings window (⌘, or the menu-bar menu). A normal Mac settings
/// window with standard chrome — not part of the notch UI. Everything here
/// saves instantly; there's no Apply button.
struct SettingsView: View {
    /// Plain reference, not observed: only used for "Show Now".
    let controller: NotchController?

    final class Selection: ObservableObject {
        static let shared = Selection()
        @Published var tab = 0
    }
    @ObservedObject private var selection = Selection.shared
    @ObservedObject private var settings = SillSettings.shared
    @ObservedObject private var keepAwake = KeepAwake.shared
    @State private var openAtLogin = LoginItem.isEnabled
    @State private var loginNeedsApproval = LoginItem.needsApproval
    @State private var loginError: String?
    @State private var language = Language.chosen
    /// What Sill is showing now.
    @State private var startLanguage = Language.chosen

    var body: some View {
        TabView(selection: $selection.tab) {
            Form {
                Section {
                    Toggle("Open Sill at login", isOn: $openAtLogin)
                        .onChange(of: openAtLogin) { wanted in
                            // "On" includes "registered, waiting for your OK".
                            let current = LoginItem.isEnabled || LoginItem.needsApproval
                            guard wanted != current else { return }
                            loginError = LoginItem.setEnabled(wanted)
                            refreshLoginState()
                        }
                    if loginNeedsApproval {
                        HStack {
                            Text("macOS wants you to allow it in Login Items.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("Open Login Items") { LoginItem.openSystemSettings() }
                                .controlSize(.small)
                        }
                    }
                    if !LoginItem.isInApplicationsFolder {
                        Text("Tip: move Sill.app into Applications first. Login items remember where the app is, so one that runs from Downloads stops working if you move or rebuild it there.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let loginError {
                        Text(L("Couldn't change it: %@", loginError))
                            .font(.caption)
                            .foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } header: {
                    Text("General")
                }
                Section {
                    LabeledContent("Pages, colours, size and pop-ups") {
                        Button("Customize Sill…") { NotificationCenter.default.post(name: .openCustomize, object: nil) }
                    }
                } header: {
                    Text("Customize")
                }
                Section {
                    Picker("Keep the Mac awake", selection: keepAwakeBinding) {
                        Text("Off").tag(0)
                        Text("For 1 hour").tag(1)
                        Text("For 3 hours").tag(3)
                        Text("Until turned off").tag(-1)
                    }
                    if let status = keepAwake.statusText {
                        Text(status)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } footer: {
                    Text("Stops the screen from sleeping (also in the menu-bar menu, where a coffee cup shows while it's on). It switches itself off when Sill quits.")
                }
                Section {
                    Picker("Language", selection: $language) {
                        ForEach(Language.allCases, id: \.self) { Text($0.name).tag($0) }
                    }
                    .onChange(of: language) { Language.chosen = $0 }
                    if language != startLanguage {
                        LabeledContent("Changes when Sill reopens") {
                            Button("Reopen Now") { Language.reopenSill() }
                        }
                    }
                }
                SupportSection()
            }
            .formStyle(.grouped)
            .tabItem { Label("General", systemImage: "gearshape") }.tag(0)
            Form {
                Section {
                    Toggle("Show my reminder", isOn: $settings.reminderEnabled)
                    Picker("Every", selection: $settings.reminderInterval) {
                        ForEach(SillSettings.reminderIntervals, id: \.self) { minutes in
                            Text(L("%ld minutes", minutes)).tag(minutes)
                        }
                    }
                    .disabled(!settings.reminderEnabled)
                    Toggle("Only while I'm working", isOn: $settings.reminderOnlyWhileWorking)
                        .disabled(!settings.reminderEnabled)
                    TextEditor(text: $settings.reminderText)
                        .font(.system(size: 12))
                        .frame(height: 96)
                        .scrollContentBackground(.hidden)
                    HStack {
                        Button("Show Now") { controller?.showReminderNow() }
                        Spacer()
                        Button("Reset Text") { settings.reminderText = SillSettings.defaultReminderText }
                            .disabled(settings.reminderText == SillSettings.defaultReminderText)
                    }
                    .controlSize(.small)
                } header: {
                    Text("Reminder")
                } footer: {
                    Text("A large card below the notch, one point per line, until you click Got it. Pauses while the screen is asleep or locked. \"Only while I'm working\" counts just the minutes you're actively using the Mac, so it never shows while you're away or idle.")
                }
                Section {
                    Toggle("Eye-break reminders (20-20-20)", isOn: $settings.eyeBreaks)
                } header: {
                    Text("Wellbeing")
                } footer: {
                    Text("Eye breaks: after 20 minutes of actually using the Mac, a quiet reminder to look about 6 m away for 20 seconds. Stepping away for 5 minutes resets it.")
                }
            }
            .formStyle(.grouped)
            .tabItem { Label("Reminders", systemImage: "bell.badge") }.tag(1)
            Form {
                Section {
                    Toggle("Remember after restart", isOn: $settings.clipboardRemember)
                    Toggle("Keep copied images", isOn: $settings.clipboardImages)
                } header: {
                    Text("Clipboard")
                } footer: {
                    Text("Up to 20 recent items plus anything you pin (right-click an item on the island). Passwords copied from password managers are never kept. Saved in ~/Library/Application Support/Sill Store/Clipboard.")
                }
            }
            .formStyle(.grouped)
            .tabItem { Label("Clipboard", systemImage: "doc.on.clipboard") }.tag(2)
            StartSettingsView()
                .tabItem { Label("Start", systemImage: "play.circle") }.tag(3)
        }
        .padding(.top, 6)
        .frame(width: 560, height: 560)
        .onAppear {
            refreshLoginState()
        }
    }

    /// Keep-awake picker ↔ KeepAwake's mode (tags: 0 off, -1 indefinitely,
    /// otherwise hours).
    private var keepAwakeBinding: Binding<Int> {
        Binding(
            get: {
                switch keepAwake.mode {
                case .off: return 0
                case .indefinitely: return -1
                case .until: return keepAwake.chosenHours
                }
            },
            set: { tag in
                switch tag {
                case 0: keepAwake.set(.off)
                case -1: keepAwake.set(.indefinitely)
                default: keepAwake.turnOn(forHours: Double(tag))
                }
            }
        )
    }

    private func refreshLoginState() {
        openAtLogin = LoginItem.isEnabled || LoginItem.needsApproval
        loginNeedsApproval = LoginItem.needsApproval
    }
}
