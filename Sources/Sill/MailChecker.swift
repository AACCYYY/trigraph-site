import AppKit
import Foundation
import Combine

/// Polls Mail.app for its unread inbox count via Apple Events — the same
/// `osascript` mechanism `MediaController` already uses for Spotify/Music,
/// no heavier than that. Works for Gmail specifically only if Gmail is
/// added as an account INSIDE Mail.app (common, but not automatic) — Mail
/// has no visibility into a Gmail account only ever checked through a
/// browser or the standalone Gmail app. A true Gmail API integration would
/// need full OAuth (a Google Cloud project, consent screen, browser login,
/// token storage) — the same scale of commitment as Spotify's Web API,
/// which this app has consistently avoided in favor of the narrower local
/// option.
final class MailChecker: ObservableObject {
    @Published private(set) var unreadCount: Int?
    /// Surfaced in diagnostics: distinguishes "no unread mail" from "Mail
    /// isn't answering" (not running, automation permission denied, or no
    /// accounts configured at all).
    private(set) var lastError: String?

    /// Fires when the unread count INCREASES — not on every poll, and not
    /// when it decreases, since marking mail as read shouldn't pop a
    /// "new mail" notification.
    var onNewMail: ((Int) -> Void)?

    private var timer: Timer?
    private let queue = DispatchQueue(label: "sill.mail", qos: .utility)
    private var previousCount: Int?

    func start() {
        guard timer == nil else { return }
        refresh()
        // 90s — mail arriving isn't as time-sensitive as the 30-minute
        // deadline reminder or the volume/charging HUDs, and Mail.app
        // Apple Events aren't as cheap to poll rapidly as a local EventKit
        // query.
        let t = Timer(timeInterval: 90, repeats: true) { [weak self] _ in self?.refresh() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func refresh() {
        // `tell application "Mail"` would LAUNCH Mail if it isn't open, so
        // only ask while it's already running (and only if the pop-up is on).
        guard SillSettings.shared.mailPopup,
              NSWorkspace.shared.runningApplications.contains(where: { $0.bundleIdentifier == "com.apple.mail" })
        else {
            previousCount = nil
            return
        }
        queue.async { [weak self] in
            let script = "tell application \"Mail\" to get unread count of inbox"
            let raw = Self.runOSA(script)
            let count = raw.flatMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
            DispatchQueue.main.async {
                guard let self else { return }
                if let count {
                    self.lastError = nil
                    if let previous = self.previousCount, count > previous {
                        self.onNewMail?(count)
                    }
                    self.previousCount = count
                    self.unreadCount = count
                } else {
                    self.lastError = "Mail unavailable"
                }
            }
        }
    }

    /// Same proven pattern as `MediaController.runOSA` — through
    /// `/usr/bin/osascript` in a child process rather than `NSAppleScript`
    /// in-process (which isn't thread-safe), with stderr discarded via
    /// `FileHandle.nullDevice` rather than a second `Pipe()` specifically to
    /// avoid the classic deadlock of blocking on stdout while stderr fills
    /// its own buffer.
    private static func runOSA(_ source: String) -> String? {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        proc.arguments = ["-e", source]
        let out = Pipe()
        proc.standardOutput = out
        proc.standardError = FileHandle.nullDevice
        proc.standardInput = FileHandle.nullDevice

        do {
            try proc.run()
        } catch {
            return nil
        }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        guard proc.terminationStatus == 0 else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
