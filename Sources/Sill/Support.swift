import AppKit
import SwiftUI

/// Sill is pay what you want: nothing is locked, there are no keys and no
/// trial. This is only the link to the shop and the first-launch welcome.
enum Support {
    private static let site = "https://getsill.pages.dev/" + (Language.isTurkish ? "tr/" : "")
    /// The website decides where ideas go, so that can change without an update.
    static let suggestURL = URL(string: "https://getsill.pages.dev/suggest")!
    static let shopURL = URL(string: "https://getsill.pages.dev/buy")!
    static let helpURL = URL(string: site + "help")!
    static let privacyURL = URL(string: site + "privacy")!
    static func openShop() { NSWorkspace.shared.open(shopURL) }

    /// False until the welcome window has been shown once.
    static var hasRunBefore: Bool {
        get { UserDefaults.standard.bool(forKey: "sillWelcomed") }
        set { UserDefaults.standard.set(newValue, forKey: "sillWelcomed") }
    }
}

/// Last section of Settings → General.
struct SupportSection: View {
    @ObservedObject private var settings = SillSettings.shared
    @ObservedObject private var updates = UpdateChecker.shared

    var body: some View {
        Section {
            LabeledContent("Made by", value: Language.isTurkish ? "Ada Yaşar" : "Ada Yasar")
            LabeledContent("Version", value: UpdateChecker.installedVersion)
            if let newer = updates.available {
                LabeledContent(L("Sill %@ is out", newer)) {
                    Button("Get the Update…") { NSWorkspace.shared.open(UpdateChecker.updateURL) }
                }
            }
            Toggle("Tell me about new versions", isOn: $settings.checkForUpdates)
            LabeledContent("Something not working?") {
                Button("Help and Contact…") { NSWorkspace.shared.open(Support.helpURL) }
            }
            LabeledContent("Have an idea for Sill?") {
                Button("Suggest a Feature…") { NSWorkspace.shared.open(Support.suggestURL) }
            }
        } header: {
            Text("About")
        } footer: {
            Text(LocalizedStringKey(L("Once a day, Sill reads the newest version number from its website. Nothing about you is sent. [Privacy](%@)", Support.privacyURL.absoluteString)))
        }
        Section {
            Button("Pay What You Want…") { Support.openShop() }
        } header: {
            Text("Support Sill")
        } footer: {
            Text("Sill is made by Ada Yasar. If it's useful to you, you can pay any amount, whenever you like. Every feature works either way.")
        }
    }
}

/// Shown once, before Sill asks macOS for anything.
struct WelcomeView: View {
    let onStart: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Welcome to Sill").font(.title2.weight(.semibold))
                    Text("Everything your notch can do, unlocked.").foregroundStyle(.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 12) {
                row("cursorarrow", "Point at the notch to peek, click it to open, and swipe sideways with two fingers to change page.")
                row("arrow.up.and.down.and.arrow.left.and.right", "Drag Sill anywhere on your screen. Open it and pull an edge to make it bigger or smaller.")
                row("tray.and.arrow.down", "Drop a file on the notch to keep it there for later.")
                row("gearshape", "Settings and Quit are in the capsule icon in your menu bar.")
            }
            Text(LocalizedStringKey(L("macOS will now ask for a few permissions, such as Calendar and Reminders. Each one is optional, and Sill doesn't upload your calendar, files or clipboard. [Privacy](%@)", Support.privacyURL.absoluteString)))
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Start Using Sill", action: onStart).keyboardShortcut(.defaultAction).controlSize(.large)
            }
        }
        .padding(26)
        .frame(width: 440)
    }

    private func row(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).frame(width: 20).foregroundStyle(.tint)
            Text(L(text)).fixedSize(horizontal: false, vertical: true)
        }
    }
}
