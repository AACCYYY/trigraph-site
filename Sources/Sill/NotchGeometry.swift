import AppKit

#if !os(macOS)
#error("Sill is a macOS application. It uses AppKit, IOKit power sources, and Apple Events, none of which exist on other platforms.")
#endif

/// Physical metrics of the target screen's notch (real or synthesised).
struct NotchGeometry {
    var screenFrame: NSRect
    var notchSize: CGSize
    /// Horizontal centre of the notch in global screen coordinates. Usually the
    /// screen's midX, but derived from the measured bezel rather than assumed.
    var notchCenterX: CGFloat
    var hasHardwareNotch: Bool
    /// Set when the island has been dragged away from the notch.
    var free: FreePlacement? = nil
    /// Where a free island may go (see `FreePlacement.area`).
    var freeArea: NSRect = .zero

    var isFree: Bool { free != nil }

    /// Width in the middle of the closed island where nothing may be drawn:
    /// the camera housing, or just a small gap when it isn't at the notch.
    var notchGap: CGFloat { isFree ? 8 : notchSize.width }

    /// The closed island's size away from the notch: a small pill.
    static let pillSize = CGSize(width: 76, height: 30)

    /// The canvas window is much larger than the island so we never resize the
    /// window mid-animation — the island grows inside a fixed canvas instead,
    /// which is the difference between a smooth spring and a stuttering one.
    static let canvasSize = CGSize(width: 760, height: 500)

    /// Room around a free island inside the canvas, for its glow and shadow.
    static let canvasMargin: CGFloat = 40

    /// Prefer the display that actually has a notch, whatever is "main" right
    /// now. `NSScreen.main` follows the key window, so on a two-monitor setup it
    /// would otherwise drag the island onto whichever screen you last clicked.
    ///
    /// Settings → Display can change that: the main display (the one with
    /// the menu bar, `NSScreen.screens[0]`), or whichever display the
    /// pointer is on. On a display without a notch, Sill draws a
    /// notch-sized island at the top centre instead.
    static func targetScreen() -> NSScreen? {
        // Dragged somewhere: stay on that display while it's connected
        // (unless the island follows the pointer).
        if let saved = FreePlacement.saved,
           SillSettings.shared.displayMode != pointerMode,
           let screen = NSScreen.screens.first(where: { FreePlacement.displayID(of: $0) == saved.display }) {
            return screen
        }
        switch SillSettings.DisplayMode(rawValue: SillSettings.shared.displayMode) ?? .builtIn {
        case .primary:
            if let primary = NSScreen.screens.first { return primary }
        case .pointer:
            if let screen = screenUnderPointer() { return screen }
        case .builtIn:
            break
        }
        if let notched = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) {
            return notched
        }
        return NSScreen.main ?? NSScreen.screens.first
    }

    static func screenUnderPointer() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
    }

    private static let pointerMode = SillSettings.DisplayMode.pointer.rawValue

    static func current() -> NotchGeometry {
        guard let saved = FreePlacement.saved, let screen = targetScreen() else { return atNotch(of: targetScreen()) }
        return free(FreePlacement(saved, in: FreePlacement.area(of: screen)), on: screen)
    }

    static func free(_ placement: FreePlacement, on screen: NSScreen) -> NotchGeometry {
        NotchGeometry(screenFrame: screen.frame,
                      notchSize: pillSize,
                      notchCenterX: screen.frame.midX,
                      hasHardwareNotch: false,
                      free: placement,
                      freeArea: FreePlacement.area(of: screen))
    }

    /// The island's home on a display: at its notch, or the top centre.
    static func atNotch(of target: NSScreen?) -> NotchGeometry {
        guard let screen = target else {
            // No attached displays (clamshell, screen-sharing teardown). Return
            // something inert rather than crashing on a force unwrap.
            Log.debug("no screens available; using placeholder geometry")
            let frame = NSRect(x: 0, y: 0, width: 1440, height: 900)
            return NotchGeometry(screenFrame: frame,
                                 notchSize: CGSize(width: 180, height: 32),
                                 notchCenterX: frame.midX,
                                 hasHardwareNotch: false)
        }

        let frame = screen.frame
        let insetTop = screen.safeAreaInsets.top

        if insetTop > 0 {
            // Apple documents both auxiliary rects as being in global screen
            // coordinates, so the notch is literally the gap between them.
            // Measuring the gap beats `width - left - right`: it survives an
            // off-centre notch and gives the true centre for free.
            if let left = screen.auxiliaryTopLeftArea,
               let right = screen.auxiliaryTopRightArea,
               right.minX > left.maxX {
                let width = right.minX - left.maxX
                let centre = (left.maxX + right.minX) / 2
                Log.debug("notch \(width)x\(insetTop) centred at \(centre) on \(NSStringFromRect(frame))")
                return NotchGeometry(screenFrame: frame,
                                     notchSize: CGSize(width: width, height: insetTop),
                                     notchCenterX: centre,
                                     hasHardwareNotch: true)
            }

            // Inset says notched but the aux rects are unavailable. A MacBook
            // notch is ~200pt; assume it is centred.
            Log.debug("auxiliary areas unavailable; assuming a centred 200pt notch")
            return NotchGeometry(screenFrame: frame,
                                 notchSize: CGSize(width: 200, height: insetTop),
                                 notchCenterX: frame.midX,
                                 hasHardwareNotch: true)
        }

        // No hardware notch: synthesise one so the island still has a home.
        Log.debug("no hardware notch on \(NSStringFromRect(frame)); synthesising 180x32")
        return NotchGeometry(screenFrame: frame,
                             notchSize: CGSize(width: 180, height: 32),
                             notchCenterX: frame.midX,
                             hasHardwareNotch: false)
    }

    /// Origin (bottom-left, global coordinates) for the canvas window.
    var windowOrigin: NSPoint {
        if let free {
            let canvas = NotchGeometry.canvasSize, margin = NotchGeometry.canvasMargin
            // Clamped the same way the island is, so an open panel pushed
            // in from the side of the screen is still inside the canvas.
            let x = min(max(free.centerX - canvas.width / 2, freeArea.minX - margin),
                        freeArea.maxX + margin - canvas.width)
            return NSPoint(x: x, y: free.growsUp ? free.edgeY - margin : free.edgeY + margin - canvas.height)
        }
        return atNotchOrigin
    }

    private var atNotchOrigin: NSPoint {
        NSPoint(
            x: notchCenterX - NotchGeometry.canvasSize.width / 2,
            y: screenFrame.maxY - NotchGeometry.canvasSize.height
        )
    }
}
