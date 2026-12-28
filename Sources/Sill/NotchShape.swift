import SwiftUI

/// The island silhouette: square at the top (flush with the bezel), rounded at
/// the bottom, with concave "flares" at the top-left and top-right so it melts
/// into the menu bar instead of sitting on it like a sticker.
///
/// The flares are drawn OUTSIDE `rect` horizontally, so the parent must not clip.
struct NotchShape: Shape {
    var topRadius: CGFloat = 12
    var bottomRadius: CGFloat = 22

    // Let SwiftUI interpolate the corner radii during the expand animation.
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topRadius, bottomRadius) }
        set {
            topRadius = newValue.first
            bottomRadius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let tr = min(topRadius, rect.height / 2)
        let br = min(bottomRadius, min(rect.height, rect.width / 2))

        var p = Path()
        // Start out on the menu bar, left of the island.
        p.move(to: CGPoint(x: rect.minX - tr, y: rect.minY))
        // Concave sweep down into the left edge.
        p.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.minY + tr),
                       control: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - br))
        p.addQuadCurve(to: CGPoint(x: rect.minX + br, y: rect.maxY),
                       control: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX - br, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY - br),
                       control: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + tr))
        p.addQuadCurve(to: CGPoint(x: rect.maxX + tr, y: rect.minY),
                       control: CGPoint(x: rect.maxX, y: rect.minY))
        p.closeSubpath()
        return p
    }
}
