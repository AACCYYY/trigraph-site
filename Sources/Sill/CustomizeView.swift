import SwiftUI

/// The Customize window (menu-bar menu, or right-click the island): how Sill
/// looks, what it shows and in which order. Everything applies straight away.
struct CustomizeView: View {
    /// Plain reference, not observed: only used by the buttons.
    let controller: NotchController?

    /// Which tab is open. Kept outside the view so the self-test can pick one.
    final class Selection: ObservableObject {
        static let shared = Selection()
        @Published var tab = 0
    }

    @ObservedObject private var settings = SillSettings.shared
    @ObservedObject private var selection = Selection.shared
    @State private var confirmReset = false

    var body: some View {
        VStack(spacing: 0) {
            WindowTabs(names: [L("Pages"), L("Look"), L("Size & position"), L("Pop-ups")], tab: $selection.tab)
            Group {
                switch selection.tab {
                case 1: look
                case 2: place
                case 3: popups
                default: pages
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            HStack {
                Button("Reset Everything…") { confirmReset = true }
                Spacer()
                Button("Show Sill") { controller?.preview() }
                    .help("Opens Sill for a few seconds")
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
        .frame(width: 560, height: 640)
        .confirmationDialog("Put everything in this window back to how it was at first?", isPresented: $confirmReset) {
            Button("Reset Everything", role: .destructive) {
                settings.resetCustomization()
                controller?.returnToNotch()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your notes, clipboard, timers and projects stay as they are.")
        }
    }

    // MARK: - Pages

    private var pages: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Drag the pages into the order you want. Switch off the ones you don't use.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 24)
                .padding(.top, 18)
            List {
                ForEach(settings.pageOrder, id: \.self) { page in
                    PageRow(page: page, settings: settings)
                }
                .onMove { settings.pageOrder.move(fromOffsets: $0, toOffset: $1) }
            }
            .listStyle(.inset)
            .scrollDisabled(true)
            .frame(height: 234)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(.quaternary, lineWidth: 1))
            .padding(.horizontal, 20)
            .padding(.top, 12)
            Form {
                Section {
                    Picker("Sill opens on", selection: $settings.openOnLastPage) {
                        Text("The first page").tag(false)
                        Text("The page I used last").tag(true)
                    }
                } footer: {
                    Text("Hidden pages are skipped when you swipe. Pop-ups that open a hidden page stay quiet.")
                }
            }
            .formStyle(.grouped)
        }
    }

    // MARK: - Look

    private var look: some View {
        Form {
            Section {
                Toggle("Glow", isOn: $settings.glowEnabled)
                HStack { Text("Glow colour"); Spacer(); swatches }
                    .disabled(!settings.glowEnabled && settings.colorScheme == 0)
                if settings.glowColor == SillSettings.customColor {
                    LabeledContent("Shade") { HueSlider(hue: $settings.customHue).frame(width: 236) }
                }
                Picker("Sill's colours", selection: $settings.colorScheme) {
                    Text("Classic black").tag(0)
                    Text("Match the glow colour").tag(1)
                }
            } header: {
                Text("Colours")
            } footer: {
                Text("Match the glow colour gives the open panel, icons and bars the same mood as the glow. While music plays, the music page still takes its colours from the album cover.")
            }
            Section {
                peekPicker("Left side", $settings.peekLeft)
                peekPicker("Right side", $settings.peekRight)
                peekPicker("Away from the notch", $settings.idleItem)
                Toggle("Show a running timer", isOn: $settings.timerOnIsland)
            } header: {
                Text("Closed island")
            } footer: {
                Text("The sides show when you point at the island. Away from the notch, the island always shows one thing.")
            }
            Section {
                Toggle("Trackpad feedback", isOn: $settings.haptics)
            } footer: {
                Text("A light tick when you swipe pages or open the island (Force Touch trackpads).")
            }
        }
        .formStyle(.grouped)
    }

    private func peekPicker(_ title: LocalizedStringKey, _ item: Binding<Int>) -> some View {
        Picker(title, selection: item) {
            ForEach(SillSettings.PeekItem.allCases, id: \.rawValue) { Text($0.name).tag($0.rawValue) }
        }
    }

    private var swatches: some View {
        HStack(spacing: 10) {
            ForEach(SillSettings.glowColors.indices, id: \.self) { index in
                let name = L(SillSettings.glowColors[index].name)
                let chosen = settings.glowColor == index
                Button { settings.glowColor = index } label: {
                    swatch(index)
                        .frame(width: 24, height: 24)
                        .padding(3)
                        .overlay(Circle().stroke(chosen ? Color.primary : .clear, lineWidth: 2))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(name)
                .accessibilityLabel(name)
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
    }

    @ViewBuilder
    private func swatch(_ index: Int) -> some View {
        if index == SillSettings.customColor {
            Circle().fill(Color(hue: settings.customHue, saturation: 0.62, brightness: 0.95))
                .overlay(Image(systemName: "slider.horizontal.3").font(.system(size: 11, weight: .bold)).foregroundStyle(.black.opacity(0.7)))
        } else if let hue = SillSettings.glowColors[index].hue {
            Circle().fill(Color(hue: hue, saturation: 0.62, brightness: 0.95))
        } else {
            Circle().fill(LinearGradient(colors: [Color(hue: 0.55, saturation: 0.4, brightness: 1), Color(hue: 0.78, saturation: 0.4, brightness: 1), Color(hue: 0.95, saturation: 0.4, brightness: 1)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
        }
    }

    // MARK: - Size & position

    private var place: some View {
        Form {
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
            } header: {
                Text("Size")
            } footer: {
                Text("You can also pull the edges of the island. A bigger panel shows more: more deadlines and clipboard items, larger artwork and a taller note.")
            }
            Section {
                LabeledContent("Position") {
                    Button("Move Back to the Notch") { controller?.returnToNotch() }
                        .controlSize(.small)
                }
                Picker("Show the island on", selection: $settings.displayMode) {
                    ForEach(SillSettings.DisplayMode.allCases, id: \.rawValue) { mode in
                        Text(mode.label).tag(mode.rawValue)
                    }
                }
                Toggle("Hide when an app or video is full screen", isOn: $settings.hideInFullScreen)
            } header: {
                Text("Position")
            } footer: {
                Text("Drag the closed island anywhere on the screen; drop it on the notch to put it back. On a display without a notch, it sits at the top centre.")
            }
        }
        .formStyle(.grouped)
    }

    private var presetBinding: Binding<Int> {
        Binding(get: { settings.panelPreset },
                set: { if SillSettings.panelSizes.indices.contains($0) { settings.setPanelSize(SillSettings.presetSize($0)) } })
    }

    // MARK: - Pop-ups

    private var popups: some View {
        Form {
            Section {
                Toggle("Volume level", isOn: $settings.volumePopup)
                Toggle("New mail", isOn: $settings.mailPopup)
                Toggle("New downloads", isOn: $settings.downloadsPopup)
                Toggle("Upcoming deadlines", isOn: $settings.deadlinePopup)
                Toggle("Charging & low battery (opens Status)", isOn: $settings.batteryPopup)
                Toggle("Timer finished (opens Timer)", isOn: $settings.timerPopup)
                Toggle("Call starting — tap to join", isOn: $settings.joinPopup)
                Toggle("Show chords from a MIDI keyboard", isOn: $settings.midiChords)
            } header: {
                Text("Pop-ups")
            } footer: {
                Text("Switch off anything you don't want the island to show by itself. The timer's chime always plays. Join works for calendar events with a Zoom, Google Meet, Teams, Webex or FaceTime link. Chords only listens, so FL Studio keeps using the keyboard as normal.")
            }
        }
        .formStyle(.grouped)
    }
}

/// The row of tabs at the top of a window. macOS 26 moves a TabView's tabs
/// into the title bar and hides them behind a » when their names are long;
/// these always fit.
struct WindowTabs: View {
    let names: [String]
    @Binding var tab: Int

    var body: some View {
        Picker("", selection: $tab) {
            ForEach(names.indices, id: \.self) { Text(names[$0]).tag($0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 4)
    }
}

/// One page in the list: its place, name, arrows and on/off switch.
private struct PageRow: View {
    let page: Int
    @ObservedObject var settings: SillSettings

    var body: some View {
        let name = L(SillSettings.pageNames[page])
        let shown = settings.isPageVisible(page)
        HStack(spacing: 12) {
            Image(systemName: "line.3.horizontal")
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
            Image(systemName: SillSettings.pageIcons[page])
                .frame(width: 22)
                .foregroundStyle(shown ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            Text(name).foregroundStyle(shown ? .primary : .secondary)
            if settings.visiblePages.first == page {
                Text("First").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            arrow("chevron.up", L("Move %@ up", name), by: -1)
            arrow("chevron.down", L("Move %@ down", name), by: 1)
            Toggle(name, isOn: Binding(
                get: { !settings.hiddenPages.contains(page) },
                set: { if $0 { settings.hiddenPages.remove(page) } else { settings.hiddenPages.insert(page) } }))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                // Never let the last visible page be switched off.
                .disabled(settings.visiblePages == [page])
        }
        .frame(height: 36)
    }

    private func arrow(_ symbol: String, _ label: String, by step: Int) -> some View {
        Button { withAnimation { settings.movePage(page, by: step) } } label: {
            Image(systemName: symbol).frame(width: 20, height: 24).contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .disabled(!settings.canMovePage(page, by: step))
        .help(label)
        .accessibilityLabel(label)
    }
}

/// A rainbow bar to pick any hue from.
private struct HueSlider: View {
    @Binding var hue: Double
    private let knob: CGFloat = 20

    var body: some View {
        GeometryReader { geo in
            let room = geo.size.width - knob
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(LinearGradient(colors: stride(from: 0.0, through: 1.0, by: 0.125).map { Color(hue: $0, saturation: 0.62, brightness: 0.95) },
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(height: 12)
                Circle()
                    .fill(Color(hue: hue, saturation: 0.62, brightness: 0.95))
                    .overlay(Circle().stroke(.white, lineWidth: 3))
                    .shadow(color: .black.opacity(0.35), radius: 1.5, y: 0.5)
                    .frame(width: knob, height: knob)
                    .offset(x: room * hue)
            }
            .frame(height: geo.size.height)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { hue = min(1, max(0, ($0.location.x - knob / 2) / room)) })
        }
        .frame(height: 24)
        .accessibilityElement()
        .accessibilityLabel(L("Shade"))
        .accessibilityValue("\(Int(hue * 100))%")
        .accessibilityAdjustableAction { hue = min(1, max(0, hue + ($0 == .increment ? 0.05 : -0.05))) }
    }
}

extension Notification.Name {
    /// Sent by the island's right-click menu, handled by AppDelegate.
    static let openCustomize = Notification.Name("sill.openCustomize")
    static let openSettings = Notification.Name("sill.openSettings")
}
