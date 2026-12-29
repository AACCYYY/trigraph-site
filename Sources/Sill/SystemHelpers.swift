import AppKit
import Combine
import IOKit.pwr_mgt

// MARK: - Full-screen detection

/// "Is the app in front showing a full-screen window on this display?"
///
/// macOS has no public "is something full screen" API, so this looks at
/// window sizes: `CGWindowListCopyWindowInfo` gives every on-screen window's
/// owner and bounds without the Screen Recording permission (only window
/// *titles* need that, and they aren't used). A full-screen window covers
/// its whole display — except on a notched MacBook, where full-screen apps
/// stop just below the notch. On that display a window that also starts
/// below the notch could just be a maximised window, so the menu bar must
/// also be hidden (it always is in a full-screen space).
enum FullScreenDetector {
    static func isFullScreenAppShowing(on screen: NSScreen) -> Bool {
        guard let front = NSWorkspace.shared.frontmostApplication,
              front.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                       kCGNullWindowID) as? [[String: Any]]
        else { return false }

        // Window bounds use a top-left origin measured from the primary
        // display; NSScreen frames use bottom-left. Convert the screen.
        let primaryHeight = NSScreen.screens.first?.frame.height ?? screen.frame.height
        let frame = screen.frame
        let target = CGRect(x: frame.minX, y: primaryHeight - frame.maxY,
                            width: frame.width, height: frame.height)
        let notchTop = screen.safeAreaInsets.top
        let menuBarHidden = screen.visibleFrame.maxY >= frame.maxY - 1

        for window in windows {
            guard let pid = window[kCGWindowOwnerPID as String] as? pid_t, pid == front.processIdentifier,
                  let layer = window[kCGWindowLayer as String] as? Int, layer == 0,
                  let boundsDict = window[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDict as CFDictionary)
            else { continue }

            let sameSides = abs(bounds.minX - target.minX) < 2 && abs(bounds.width - target.width) < 2
            let sameBottom = abs(bounds.maxY - target.maxY) < 2
            guard sameSides, sameBottom else { continue }

            let topOffset = bounds.minY - target.minY
            if abs(topOffset) < 2 { return true }                       // covers everything
            if notchTop > 0, abs(topOffset - notchTop) < 2, menuBarHidden { return true } // below the notch
        }
        return false
    }
}

// MARK: - Keep awake

/// Stops the display (and so the Mac) from sleeping while on, using Apple's
/// standard power assertion — the same mechanism `caffeinate` and video
/// players use. Shows up in Activity Monitor → Energy → "Preventing Sleep".
/// Off again whenever Sill quits; never saved across restarts on purpose.
final class KeepAwake: ObservableObject {
    static let shared = KeepAwake()

    enum Mode: Equatable {
        case off
        case until(Date)
        case indefinitely
    }

    @Published private(set) var mode: Mode = .off
    /// Which timed option was picked last (1 or 3 hours), for showing the
    /// right tick in the menu and Settings.
    private(set) var chosenHours: Int = 0

    private var assertionID: IOPMAssertionID = 0
    private var holding = false
    private var expiryTimer: Timer?

    var isOn: Bool { mode != .off }

    func set(_ newMode: Mode) {
        expiryTimer?.invalidate()
        expiryTimer = nil
        mode = newMode

        switch newMode {
        case .off:
            release()
        case .indefinitely:
            hold()
        case .until(let end):
            hold()
            let t = Timer(fire: end, interval: 0, repeats: false) { [weak self] _ in self?.set(.off) }
            RunLoop.main.add(t, forMode: .common)
            expiryTimer = t
        }
    }

    func turnOn(forHours hours: Double) {
        chosenHours = Int(hours)
        set(.until(Date().addingTimeInterval(hours * 3600)))
    }

    /// e.g. "Keeping awake until 14:30" / "Keeping awake".
    var statusText: String? {
        switch mode {
        case .off: return nil
        case .indefinitely: return L("Keeping awake")
        case .until(let end):
            let formatter = DateFormatter()
            formatter.dateStyle = .none
            formatter.timeStyle = .short
            return L("Keeping awake until %@", formatter.string(from: end))
        }
    }

    private func hold() {
        guard !holding else { return }
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "Sill: Keep Awake" as CFString,
            &assertionID)
        holding = result == kIOReturnSuccess
        if !holding { Log.debug("keep awake: assertion failed (\(result))") }
    }

    private func release() {
        guard holding else { return }
        IOPMAssertionRelease(assertionID)
        holding = false
    }
}
