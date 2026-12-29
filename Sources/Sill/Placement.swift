import AppKit
import SwiftUI

/// Where the island sits when it has been dragged away from the notch.
///
/// `edgeY` is the edge that stays put when the island grows: the top edge
/// when it opens downwards, the bottom edge when it opens upwards (used in
/// the lower half of the screen, so the panel never opens off the bottom).
struct FreePlacement: Equatable {
    var centerX: CGFloat
    var edgeY: CGFloat
    var growsUp: Bool

    /// Gap kept between the island and the edges of the screen.
    static let margin: CGFloat = 4

    /// The placement that puts the island exactly at `rect`.
    init(rect: NSRect, in area: NSRect) {
        let r = Self.clamp(rect, in: area)
        growsUp = r.midY < area.midY
        centerX = r.midX
        edgeY = growsUp ? r.minY : r.maxY
    }

    /// Rect for an island of `size`, always fully inside `area`.
    func rect(for size: CGSize, in area: NSRect) -> NSRect {
        Self.clamp(NSRect(x: centerX - size.width / 2,
                          y: growsUp ? edgeY : edgeY - size.height,
                          width: size.width, height: size.height), in: area)
    }

    static func clamp(_ rect: NSRect, in area: NSRect) -> NSRect {
        var r = rect
        r.origin.x = min(max(r.minX, area.minX + margin), max(area.minX + margin, area.maxX - margin - r.width))
        r.origin.y = min(max(r.minY, area.minY + margin), max(area.minY + margin, area.maxY - margin - r.height))
        return r
    }

    /// Everywhere the island may go: the whole screen except the menu bar
    /// (and the physical notch in it, where nothing could be seen).
    static func area(of screen: NSScreen) -> NSRect {
        var area = screen.frame
        let top = min(screen.visibleFrame.maxY, screen.frame.maxY - screen.safeAreaInsets.top)
        area.size.height = top - area.minY
        return area
    }

    // MARK: Saving — as fractions, so it survives a resolution change.

    private static let key = "sillSetting.freePlacement"

    struct Saved { var x, y: Double; var growsUp: Bool; var display: Int }

    static var saved: Saved? {
        guard let d = UserDefaults.standard.dictionary(forKey: key),
              let x = d["x"] as? Double, let y = d["y"] as? Double,
              let up = d["up"] as? Bool, let display = d["display"] as? Int else { return nil }
        return Saved(x: x, y: y, growsUp: up, display: display)
    }

    static func clearSaved() { UserDefaults.standard.removeObject(forKey: key) }

    func save(on screen: NSScreen) {
        let area = Self.area(of: screen)
        guard area.width > 0, area.height > 0 else { return }
        UserDefaults.standard.set([
            "x": Double((centerX - area.minX) / area.width),
            "y": Double((edgeY - area.minY) / area.height),
            "up": growsUp,
            "display": Self.displayID(of: screen),
        ] as [String: Any], forKey: Self.key)
    }

    init(_ saved: Saved, in area: NSRect) {
        centerX = area.minX + area.width * CGFloat(saved.x)
        edgeY = area.minY + area.height * CGFloat(saved.y)
        growsUp = saved.growsUp
    }

    static func displayID(of screen: NSScreen) -> Int {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.intValue ?? 0
    }
}

/// Which edges of the open panel are being pulled.
struct ResizeEdges: OptionSet, Equatable {
    let rawValue: Int
    static let left = ResizeEdges(rawValue: 1)
    static let right = ResizeEdges(rawValue: 2)
    static let top = ResizeEdges(rawValue: 4)
    static let bottom = ResizeEdges(rawValue: 8)

    /// How far outside the panel its edges can still be grabbed.
    static let reach: CGFloat = 10

    /// The edges of the closed pill at `rect` (only away from the notch).
    /// Thin, so the rest of the pill still moves it.
    static func atPill(_ point: NSPoint, in rect: NSRect) -> ResizeEdges {
        guard rect.insetBy(dx: -5, dy: -5).contains(point) else { return [] }
        var edges: ResizeEdges = []
        if point.x < rect.minX + 5 { edges.insert(.left) }
        if point.x > rect.maxX - 5 { edges.insert(.right) }
        if point.y < rect.minY + 3 { edges.insert(.bottom) }
        if point.y > rect.maxY - 3 { edges.insert(.top) }
        return edges
    }

    /// The edges under `point`, for an open panel at `rect`. Corners are a
    /// little bigger than the sides because they're what people aim for.
    static func at(_ point: NSPoint, in rect: NSRect, docked: Bool) -> ResizeEdges {
        guard rect.insetBy(dx: -reach, dy: -reach).contains(point) else { return [] }
        var edges: ResizeEdges = []
        if point.x < rect.minX + 7 { edges.insert(.left) }
        if point.x > rect.maxX - 7 { edges.insert(.right) }
        if point.y < rect.minY + 5 { edges.insert(.bottom) }
        // Attached to the notch, the top edge can't move.
        if !docked, point.y > rect.maxY - 5 { edges.insert(.top) }

        let nearLeft = point.x < rect.minX + 16, nearRight = point.x > rect.maxX - 16
        let nearBottom = point.y < rect.minY + 16, nearTop = !docked && point.y > rect.maxY - 16
        if !edges.isEmpty {
            if nearLeft { edges.insert(.left) }
            if nearRight { edges.insert(.right) }
            if nearBottom { edges.insert(.bottom) }
            if nearTop { edges.insert(.top) }
        }
        return edges
    }

    var cursor: NSCursor {
        let horizontal = contains(.left) || contains(.right)
        let vertical = contains(.top) || contains(.bottom)
        if horizontal && vertical {
            if #available(macOS 15.0, *) {
                let corner: NSCursor.FrameResizePosition = contains(.top)
                    ? (contains(.left) ? .topLeft : .topRight) : (contains(.left) ? .bottomLeft : .bottomRight)
                return .frameResize(position: corner, directions: .all)
            }
            return .crosshair
        }
        return horizontal ? .resizeLeftRight : .resizeUpDown
    }
}

/// macOS ignores cursor changes from an app that isn't in front, and Sill
/// never is. This asks the window server to accept them. If a future macOS
/// drops it, only the arrows are lost; dragging still works.
enum BackgroundCursor {
    static let allow: Void = {
        typealias Connection = @convention(c) () -> Int32
        typealias SetProperty = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32
        let all = UnsafeMutableRawPointer(bitPattern: -2)
        guard let main = dlsym(all, "CGSMainConnectionID") ?? dlsym(all, "_CGSDefaultConnection"),
              let set = dlsym(all, "CGSSetConnectionProperty") else { return }
        let id = unsafeBitCast(main, to: Connection.self)()
        _ = unsafeBitCast(set, to: SetProperty.self)(id, id, "SetsCursorInBackground" as CFString, kCFBooleanTrue)
    }()
}

/// How the open panel is laid out at its current size.
///
/// Text grows more slowly than the panel (with the square root of it), and
/// the rest of the added room goes to the pages, which use it to show more:
/// more deadlines and clipboard rows, bigger artwork, a taller note.
struct PanelLayout: Equatable {
    /// On-screen size.
    var size: CGSize
    /// How much everything is magnified.
    var scale: CGFloat
    /// The size pages are laid out at, before `scale`. Never smaller than
    /// `base`, which every page is known to fit in.
    var logical: CGSize { CGSize(width: size.width / scale, height: size.height / scale) }

    static let base = CGSize(width: 296, height: 150)
    static let minimum = CGSize(width: 252, height: 120)
    static let maximum = CGSize(width: 620, height: 400)
    private static let minScale: CGFloat = 0.85
    /// Height every page fits in (82), plus the dots and padding (27.5).
    private static let pageHeight: CGFloat = 109.5
    /// Height of the drag bar on a panel away from the notch.
    static let dragBar: CGFloat = 16

    /// `notch` is the height the notch takes up, or nil away from it.
    init(width: CGFloat, height: CGFloat, screen: CGSize, notch: CGFloat?) {
        let inset = notch ?? 0
        let needed = Self.pageHeight + (notch == nil ? Self.dragBar : 0)
        let minW = (Self.base.width * Self.minScale).rounded(.up)
        let minH = (needed * Self.minScale + inset).rounded(.up)
        let maxW = max(minW, min(Self.maximum.width, screen.width - 40))
        let maxH = max(minH, min(Self.maximum.height, screen.height / 2 - 20))
        size = CGSize(width: min(max(width, minW), maxW).rounded(),
                      height: min(max(height, minH), maxH).rounded())
        let fit = min(size.width / Self.base.width, (size.height - inset) / needed)
        scale = fit > 1 ? fit.squareRoot() : fit
    }
}
