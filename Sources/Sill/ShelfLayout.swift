import AppKit

/// Where each file on the closed island goes. The bar grows with the number
/// of files so every one keeps its icon: half to the left of the notch,
/// half to the right, then the clear button. Past what's reasonable to
/// cover of the menu bar, the icons shrink instead of disappearing.
struct ShelfLayout: Equatable {
    let left: Int
    let right: Int
    /// Distance from one icon to the next, and the icon's own size.
    let pitch: CGFloat
    let icon: CGFloat
    /// Room on each side of the notch.
    let side: CGFloat

    static let padding: CGFloat = 8
    static let clearButton: CGFloat = 13
    private static let fullPitch: CGFloat = 20
    private static let maxSide: CGFloat = 240
    private static let rightExtra: CGFloat = padding + clearButton + 8

    init(count: Int) {
        left = (count + 1) / 2
        right = count / 2
        let leftNeeds = Self.padding + 4, rightNeeds = Self.rightExtra
        let full = max(leftNeeds + CGFloat(left) * Self.fullPitch, rightNeeds + CGFloat(right) * Self.fullPitch)
        side = min(full, Self.maxSide)
        pitch = full <= Self.maxSide ? Self.fullPitch
            : min((side - leftNeeds) / CGFloat(max(left, 1)), (side - rightNeeds) / CGFloat(max(right, 1)))
        icon = min(16, pitch * 0.86)
    }

    /// Centre of an icon, from the left end of a bar `width` wide.
    func centerX(_ index: Int, width: CGFloat) -> CGFloat {
        if index < left { return Self.padding + pitch * (CGFloat(index) + 0.5) - (pitch - icon) / 2 }
        let start = width - Self.rightExtra + 4 - CGFloat(right) * pitch
        return start + pitch * (CGFloat(index - left) + 0.5)
    }

    func clearX(width: CGFloat) -> CGFloat { width - Self.padding - Self.clearButton / 2 }

    /// The file under `x`, if any.
    func index(at x: CGFloat, width: CGFloat) -> Int? {
        (0..<(left + right)).first { abs(centerX($0, width: width) - x) <= pitch / 2 }
    }
}
