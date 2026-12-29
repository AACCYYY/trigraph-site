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

    /// The part of the screen a side panel covers: no menu bar, no Dock.
    var tileArea: NSRect = .zero
    /// The window Sill is drawn in: everywhere the island can currently
    /// reach, plus room for its glow. Never resized while something animates.
    var canvas: NSRect = .zero

    var isFree: Bool { free != nil }

    /// Where the open panel goes when it covers a side of the screen.
    func tile(_ side: FreePlacement.Side, fraction: Double = SillSettings.shared.sideWidth) -> NSRect {
        let area = tileArea.insetBy(dx: 8, dy: 8)
        let width = min(max(area.width * CGFloat(fraction), 324), area.width * 0.8).rounded()
        return NSRect(x: side == .left ? area.minX : area.maxX - width, y: area.minY, width: width, height: area.height)
    }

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
    static let canvasMargin: CGFloat = 60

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

    /// `roomy` makes the canvas the whole screen, for as long as the island
    /// is being dragged around it.
    static func free(_ placement: FreePlacement, on screen: NSScreen, roomy: Bool = false) -> NotchGeometry {
        let area = FreePlacement.area(of: screen)
        var g = NotchGeometry(screenFrame: screen.frame,
                              notchSize: pillSize,
                              notchCenterX: screen.frame.midX,
                              hasHardwareNotch: false,
                              free: placement,
                              freeArea: area,
                              tileArea: screen.visibleFrame.intersection(area))
        if roomy {
            g.canvas = screen.frame
        } else {
            let settings = SillSettings.shared
            let open = placement.side.map { g.tile($0) }
                ?? placement.rect(for: PanelLayout(width: settings.panelWidth, height: settings.panelHeight, screen: area.size, notch: nil).size, in: area)
            // Wide enough for a full shelf and the name of a file on it.
            let closed = placement.rect(for: CGSize(width: 700, height: 60), in: area)
            g.canvas = open.union(closed).insetBy(dx: -canvasMargin, dy: -canvasMargin).integral
        }
        return g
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
                                 hasHardwareNotch: false).withCanvas()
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
                                     hasHardwareNotch: true).withCanvas()
            }

            // Inset says notched but the aux rects are unavailable. A MacBook
            // notch is ~200pt; assume it is centred.
            Log.debug("auxiliary areas unavailable; assuming a centred 200pt notch")
            return NotchGeometry(screenFrame: frame,
                                 notchSize: CGSize(width: 200, height: insetTop),
                                 notchCenterX: frame.midX,
                                 hasHardwareNotch: true).withCanvas()
        }

        // No hardware notch: synthesise one so the island still has a home.
        Log.debug("no hardware notch on \(NSStringFromRect(frame)); synthesising 180x32")
        return NotchGeometry(screenFrame: frame,
                             notchSize: CGSize(width: 180, height: 32),
                             notchCenterX: frame.midX,
                             hasHardwareNotch: false).withCanvas()
    }

    /// The canvas for an island at the notch.
    private func atNotchCanvas() -> NSRect {
        NSRect(x: notchCenterX - NotchGeometry.canvasSize.width / 2, y: screenFrame.maxY - NotchGeometry.canvasSize.height,
               width: NotchGeometry.canvasSize.width, height: NotchGeometry.canvasSize.height)
    }

    fileprivate func withCanvas() -> NotchGeometry {
        var g = self
        g.canvas = atNotchCanvas()
        return g
    }
}
