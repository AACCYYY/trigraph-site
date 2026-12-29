import AppKit
import SwiftUI

/// Sill is pay what you want: nothing is locked, there are no keys and no
/// trial. This is only the link to the shop and the first-launch welcome.
enum Support {
    static let shopURL = URL(string: "https://getsill.pages.dev/buy")!
    static func openShop() { NSWorkspace.shared.open(shopURL) }

    /// False until the welcome window has been shown once.
    static var hasRunBefore: Bool {
        get { UserDefaults.standard.bool(forKey: "sillWelcomed") }
        set { UserDefaults.standard.set(newValue, forKey: "sillWelcomed") }
    }
}

/// Settings → Support.
struct SupportView: View {
    private let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"

    var body: some View {
        Form {
            Section {
                LabeledContent("Version", value: version)
                Button("Pay What You Want…") { Support.openShop() }
            } header: {
                Text("Support Sill")
            } footer: {
                Text("Sill is made by one person. If it's useful to you, you can pay any amount, whenever you like. Every feature works either way.")
            }
        }
        .formStyle(.grouped)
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
            Text("macOS will now ask for a few permissions, such as Calendar and Reminders. Each one is optional, and Sill doesn't upload your calendar, files or clipboard.")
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
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }
}
