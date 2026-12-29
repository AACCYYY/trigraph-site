import AppKit
import Combine
import ServiceManagement

/// Every user-facing switch in Sill, in one place, saved in UserDefaults so
/// it survives relaunches. The Settings window edits these; the controller
/// checks them before showing anything.
final class SillSettings: ObservableObject {
    static let shared = SillSettings()

    // Pop-ups
    @Published var volumePopup: Bool { didSet { save(volumePopup, "volumePopup") } }
    @Published var mailPopup: Bool { didSet { save(mailPopup, "mailPopup") } }
    @Published var downloadsPopup: Bool { didSet { save(downloadsPopup, "downloadsPopup") } }
    @Published var deadlinePopup: Bool { didSet { save(deadlinePopup, "deadlinePopup") } }
    /// Charging plugged/unplugged, low battery and "optimal" 80% — all of
    /// these open the status page on their own.
    @Published var batteryPopup: Bool { didSet { save(batteryPopup, "batteryPopup") } }
    /// A timer phase finishing opens the timer page (the sound always plays).
    @Published var timerPopup: Bool { didSet { save(timerPopup, "timerPopup") } }

    // Wellbeing & feel
    @Published var eyeBreaks: Bool { didSet { save(eyeBreaks, "eyeBreaks") } }
    @Published var haptics: Bool { didSet { save(haptics, "haptics") } }

    // Personal reminder card
    @Published var reminderEnabled: Bool { didSet { save(reminderEnabled, "reminderEnabled") } }
    /// Minutes between reminders.
    @Published var reminderInterval: Int {
        didSet { UserDefaults.standard.set(reminderInterval, forKey: Self.prefix + "reminderInterval") }
    }
    /// Count only minutes you're actually using the Mac (input in the last
    /// minute), so the reminder never pops up while you're away or idle.
    @Published var reminderOnlyWhileWorking: Bool { didSet { save(reminderOnlyWhileWorking, "reminderOnlyWhileWorking") } }
    /// One point per line.
    @Published var reminderText: String {
        didSet { UserDefaults.standard.set(reminderText, forKey: Self.prefix + "reminderText") }
    }

    static let reminderIntervals = [5, 10, 15, 20, 30, 45, 60]
    static let defaultReminderText = [L("Drink some water."), L("Sit up straight."), L("One thing at a time.")].joined(separator: "\n")

    /// The non-empty lines of the reminder text.
    var reminderPoints: [String] {
        reminderText.split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// Show chord names on the island while playing a MIDI keyboard.
    @Published var midiChords: Bool { didSet { save(midiChords, "midiChords") } }

    // Calendar
    /// "Join" pop-up when a calendar event with a Zoom/Meet/Teams link starts.
    @Published var joinPopup: Bool { didSet { save(joinPopup, "joinPopup") } }

    // Clipboard
    /// Keep clipboard history (and pins) after Sill quits.
    @Published var clipboardRemember: Bool { didSet { save(clipboardRemember, "clipboardRemember") } }
    /// Also keep copied images, not just text.
    @Published var clipboardImages: Bool { didSet { save(clipboardImages, "clipboardImages") } }

    // Updates
    /// Read the newest version number from Sill's website once a day.
    @Published var checkForUpdates: Bool { didSet { save(checkForUpdates, "checkForUpdates") } }

    // Display
    /// Which screen the island lives on — see `DisplayMode`.
    @Published var displayMode: Int { didSet { UserDefaults.standard.set(displayMode, forKey: Self.prefix + "displayMode") } }
    /// Hide the island while an app or video is full screen.
    @Published var hideInFullScreen: Bool { didSet { save(hideInFullScreen, "hideInFullScreen") } }

    // Look
    @Published var glowEnabled: Bool { didSet { save(glowEnabled, "glowEnabled") } }
    /// Index into `glowColors` (0 = prism, the original white shimmer).
    @Published var glowColor: Int { didSet { UserDefaults.standard.set(glowColor, forKey: Self.prefix + "glowColor") } }
    /// The open panel's size in points. Drag its edges, or Settings → Island.
    @Published var panelWidth: Double { didSet { UserDefaults.standard.set(panelWidth, forKey: Self.prefix + "panelWidth") } }
    @Published var panelHeight: Double { didSet { UserDefaults.standard.set(panelHeight, forKey: Self.prefix + "panelHeight") } }

    enum DisplayMode: Int, CaseIterable {
        case builtIn = 0, primary = 1, pointer = 2
        var label: String {
            switch self {
            case .builtIn: return L("Built-in display (with the notch)")
            case .primary: return L("Main display (with the menu bar)")
            case .pointer: return L("Whichever display the pointer is on")
            }
        }
    }

    /// 0 = classic black, 1 = colours that match the glow (see Theme).
    @Published var colorScheme: Int { didSet { UserDefaults.standard.set(colorScheme, forKey: Self.prefix + "colorScheme") } }

    /// (name, hue) — hue nil means the prism shimmer.
    static let glowColors: [(name: String, hue: Double?)] = [
        ("Prism", nil), ("Blue", 0.60), ("Purple", 0.76), ("Pink", 0.92),
        ("Green", 0.36), ("Orange", 0.08),
    ]

    /// (name, scale) for the open panel.
    static let panelSizes: [(name: String, scale: CGFloat)] = [
        ("Small", 0.9), ("Standard", 1.0), ("Large", 1.4), ("Extra large", 1.9),
    ]

    func setPanelSize(_ size: CGSize) {
        if panelWidth != Double(size.width) { panelWidth = Double(size.width) }
        if panelHeight != Double(size.height) { panelHeight = Double(size.height) }
    }

    static func presetSize(_ index: Int) -> CGSize {
        let scale = panelSizes[index].scale
        return CGSize(width: (PanelLayout.base.width * scale).rounded(), height: (PanelLayout.base.height * scale).rounded())
    }

    /// The preset matching the current size, or -1 for a custom one.
    var panelPreset: Int {
        Self.panelSizes.indices.first {
            let p = Self.presetSize($0)
            return Double(p.width) == panelWidth && Double(p.height) == panelHeight
        } ?? -1
    }

    var glowHue: Double? {
        Self.glowColors.indices.contains(glowColor) ? Self.glowColors[glowColor].hue : nil
    }

    /// Pages switched off in Settings (0 media, 1 status, 2 timer,
    /// 3 utility, 4 studio). At least one page always stays visible.
    @Published var hiddenPages: Set<Int> {
        didSet { UserDefaults.standard.set(Array(hiddenPages), forKey: Self.prefix + "hiddenPages") }
    }

    static let pageNames = ["Media", "Status", "Timer", "Clipboard & note", "Studio"]
    static let allPages = Array(0..<pageNames.count)

    private static let prefix = "sillSetting."

    private init() {
        func load(_ key: String, _ fallback: Bool) -> Bool {
            UserDefaults.standard.object(forKey: Self.prefix + key) as? Bool ?? fallback
        }
        volumePopup = load("volumePopup", true)
        mailPopup = load("mailPopup", true)
        downloadsPopup = load("downloadsPopup", true)
        deadlinePopup = load("deadlinePopup", true)
        batteryPopup = load("batteryPopup", true)
        timerPopup = load("timerPopup", true)
        eyeBreaks = load("eyeBreaks", true)
        haptics = load("haptics", true)
        midiChords = load("midiChords", true)
        checkForUpdates = load("checkForUpdates", true)
        reminderEnabled = load("reminderEnabled", false)
        reminderOnlyWhileWorking = load("reminderOnlyWhileWorking", true)
        reminderInterval = UserDefaults.standard.object(forKey: Self.prefix + "reminderInterval") as? Int ?? 30
        reminderText = UserDefaults.standard.string(forKey: Self.prefix + "reminderText") ?? Self.defaultReminderText
        joinPopup = load("joinPopup", true)
        clipboardRemember = load("clipboardRemember", true)
        clipboardImages = load("clipboardImages", true)
        displayMode = UserDefaults.standard.object(forKey: Self.prefix + "displayMode") as? Int ?? 0
        hideInFullScreen = load("hideInFullScreen", false)
        glowEnabled = load("glowEnabled", true)
        colorScheme = UserDefaults.standard.object(forKey: Self.prefix + "colorScheme") as? Int ?? 0
        glowColor = UserDefaults.standard.object(forKey: Self.prefix + "glowColor") as? Int ?? 0
        // 1.0 saved a preset (small / standard / large) instead of a size.
        let oldScales: [Double] = [0.9, 1.0, 1.15]
        let oldIndex = UserDefaults.standard.object(forKey: Self.prefix + "panelSize") as? Int ?? 1
        let oldScale = oldScales.indices.contains(oldIndex) ? oldScales[oldIndex] : 1
        panelWidth = UserDefaults.standard.object(forKey: Self.prefix + "panelWidth") as? Double
            ?? (Double(PanelLayout.base.width) * oldScale).rounded()
        panelHeight = UserDefaults.standard.object(forKey: Self.prefix + "panelHeight") as? Double
            ?? (Double(PanelLayout.base.height) * oldScale).rounded()
        let hidden = Set(UserDefaults.standard.array(forKey: Self.prefix + "hiddenPages") as? [Int] ?? [])
        hiddenPages = hidden
    }

    private func save(_ value: Bool, _ key: String) {
        UserDefaults.standard.set(value, forKey: Self.prefix + key)
    }

    /// The pages the island actually shows, in order. Never empty.
    var visiblePages: [Int] {
        let pages = Self.allPages.filter { !hiddenPages.contains($0) }
        return pages.isEmpty ? [0] : pages
    }

    func isPageVisible(_ page: Int) -> Bool { visiblePages.contains(page) }
}

/// "Open Sill at login", through Apple's standard login-item API
/// (SMAppService, macOS 13+). The switch lives in System Settings' own
/// Login Items list too, so it can be turned off from either place.
enum LoginItem {
    static var status: SMAppService.Status { SMAppService.mainApp.status }
    static var isEnabled: Bool { status == .enabled }
    static var needsApproval: Bool { status == .requiresApproval }

    /// The login item remembers where the app lives. Running it from
    /// Downloads works until you move or rebuild it there; /Applications is
    /// the place it should live.
    static var isInApplicationsFolder: Bool {
        Bundle.main.bundlePath.hasPrefix("/Applications/")
            || Bundle.main.bundlePath.hasPrefix(NSHomeDirectory() + "/Applications/")
    }

    static func setEnabled(_ enabled: Bool) -> String? {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return nil
        } catch {
            Log.debug("login item change failed: \(error)")
            return error.localizedDescription
        }
    }

    static func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}

/// A light trackpad "tick" (Force Touch trackpads only; does nothing on
/// others). It's only felt while a finger is on the trackpad — which is
/// exactly when swiping or clicking the island.
enum Haptics {
    static func tick() {
        guard SillSettings.shared.haptics else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }
}
