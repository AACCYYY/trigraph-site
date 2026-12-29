import SwiftUI

/// Sill's Settings window (⌘, or the menu-bar menu). A normal Mac settings
/// window with standard chrome — not part of the notch UI. Everything here
/// saves instantly; there's no Apply button.
struct SettingsView: View {
    /// Plain reference, not observed: only used for "Show Now".
    let controller: NotchController?

    @ObservedObject private var settings = SillSettings.shared
    @ObservedObject private var keepAwake = KeepAwake.shared
    @State private var openAtLogin = LoginItem.isEnabled
    @State private var loginNeedsApproval = LoginItem.needsApproval
    @State private var loginError: String?
    @State private var language = Language.chosen
    /// What Sill is showing now.
    @State private var startLanguage = Language.chosen

    var body: some View {
        TabView {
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
                    Picker("Show the island on", selection: $settings.displayMode) {
                        ForEach(SillSettings.DisplayMode.allCases, id: \.rawValue) { mode in
                            Text(mode.label).tag(mode.rawValue)
                        }
                    }
                    Toggle("Hide when an app or video is full screen", isOn: $settings.hideInFullScreen)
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
                } header: {
                    Text("Display")
                } footer: {
                    Text("On a display without a notch, the island sits at the top centre. Keep awake stops the screen from sleeping (also in the menu-bar menu, where a coffee cup shows while it's on); it switches itself off when Sill quits.")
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
            .tabItem { Label("General", systemImage: "gearshape") }
            Form {
                Section {
                    Toggle("Volume level", isOn: $settings.volumePopup)
                    Toggle("New mail", isOn: $settings.mailPopup)
                    Toggle("New downloads", isOn: $settings.downloadsPopup)
                    Toggle("Upcoming deadlines", isOn: $settings.deadlinePopup)
                    Toggle("Charging & low battery (opens Status)", isOn: $settings.batteryPopup)
                    Toggle("Timer finished (opens Timer)", isOn: $settings.timerPopup)
                    Toggle("Call starting — tap to join", isOn: $settings.joinPopup)
                } header: {
                    Text("Pop-ups")
                } footer: {
                    Text("Switch off anything you don't want the island to show by itself. The timer's chime always plays. Join works for calendar events with a Zoom, Google Meet, Teams, Webex or FaceTime link.")
                }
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
            .tabItem { Label("Pop-ups", systemImage: "bell.badge") }
            Form {
                Section {
                    ForEach(SillSettings.allPages, id: \.self) { page in
                        Toggle(L(SillSettings.pageNames[page]), isOn: pageBinding(page))
                            // Never let the last visible page be switched off.
                            .disabled(settings.visiblePages == [page])
                    }
                } header: {
                    Text("Pages")
                } footer: {
                    Text("Hidden pages are skipped when you swipe. Pop-ups that open a hidden page stay quiet.")
                }
                Section {
                    Picker("Size", selection: presetBinding) {
                        ForEach(SillSettings.panelSizes.indices, id: \.self) { index in
                            Text(L(SillSettings.panelSizes[index].name)).tag(index)
                        }
                    }
                    .pickerStyle(.segmented)
                    LabeledContent("Width") {
                        Slider(value: $settings.panelWidth,
                               in: Double(PanelLayout.minimum.width)...Double(PanelLayout.maximum.width))
                    }
                    LabeledContent("Height") {
                        Slider(value: $settings.panelHeight,
                               in: Double(PanelLayout.minimum.height)...Double(PanelLayout.maximum.height))
                    }
                    LabeledContent("Position") {
                        Button("Move Back to the Notch") { controller?.returnToNotch() }
                            .controlSize(.small)
                    }
                } header: {
                    Text("Size & position")
                } footer: {
                    Text("Drag the closed island anywhere on the screen; drop it on the notch to put it back. To resize, open it and pull its sides, bottom or corners. A bigger panel shows more: more deadlines and clipboard items, larger artwork and a taller note.")
                }
                Section {
                    Toggle("Glow", isOn: $settings.glowEnabled)
                    Picker("Glow colour", selection: $settings.glowColor) {
                        ForEach(SillSettings.glowColors.indices, id: \.self) { index in
                            Text(L(SillSettings.glowColors[index].name)).tag(index)
                        }
                    }
                    .disabled(!settings.glowEnabled && settings.colorScheme == 0)
                    Picker("Sill's colours", selection: $settings.colorScheme) {
                        Text("Classic black").tag(0)
                        Text("Match the glow colour").tag(1)
                    }
                    Toggle("Trackpad feedback", isOn: $settings.haptics)
                    Toggle("Show chords from a MIDI keyboard", isOn: $settings.midiChords)
                } header: {
                    Text("Look")
                } footer: {
                    Text("Match the glow colour gives the open panel, icons and bars the same mood as the glow. While music plays, the music page still takes its colours from the album cover. Trackpad feedback is a light tick when you swipe pages or open the island (Force Touch trackpads). MIDI chords: play a connected keyboard and the closed island names the chord; it only listens, so FL Studio keeps using the keyboard as normal.")
                }
            }
            .formStyle(.grouped)
            .tabItem { Label("Island", systemImage: "capsule") }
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
            .tabItem { Label("Clipboard", systemImage: "doc.on.clipboard") }
            StartSettingsView()
                .tabItem { Label("Start", systemImage: "play.circle") }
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

    private var presetBinding: Binding<Int> {
        Binding(get: { settings.panelPreset },
                set: { if SillSettings.panelSizes.indices.contains($0) { settings.setPanelSize(SillSettings.presetSize($0)) } })
    }

    private func pageBinding(_ page: Int) -> Binding<Bool> {
        Binding(
            get: { !settings.hiddenPages.contains(page) },
            set: { visible in
                if visible {
                    settings.hiddenPages.remove(page)
                } else {
                    settings.hiddenPages.insert(page)
                }
            }
        )
    }

    private func refreshLoginState() {
        openAtLogin = LoginItem.isEnabled || LoginItem.needsApproval
        loginNeedsApproval = LoginItem.needsApproval
    }
}
