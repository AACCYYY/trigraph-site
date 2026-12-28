import AppKit
import QuartzCore
import SwiftUI

/// The big reminder card: drops down just below the notch, in the island's
/// own black style, and stays until you click "Got it". Its own floating
/// panel (not the island) so it can be properly large without fighting the
/// island's measured layouts. It never takes keyboard focus from the app
/// you're in — clicking "Got it" is all it needs.
final class ReminderCardController {
    private var panel: ReminderPanel?
    private(set) var isShowing = false

    static let width: CGFloat = 460

    func show(points: [String], below geometry: NotchGeometry) {
        guard !points.isEmpty else { return }
        let panel = self.panel ?? makePanel()
        self.panel = panel

        let host = NSHostingView(rootView: ReminderCardView(points: points) { [weak self] in self?.dismiss() })
        panel.contentView = host
        let height = host.fittingSize.height

        // Centred under the notch, a little below it.
        let x = geometry.notchCenterX - Self.width / 2
        let finalY = geometry.screenFrame.maxY - geometry.notchSize.height - 14 - height
        let finalFrame = NSRect(x: x, y: finalY, width: Self.width, height: height)

        if isShowing {
            panel.setFrame(finalFrame, display: true)
            return
        }
        isShowing = true
        // Drop in: start 16pt higher and transparent, slide/fade into place.
        panel.setFrame(finalFrame.offsetBy(dx: 0, dy: 16), display: false)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.35
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(finalFrame, display: true)
            panel.animator().alphaValue = 1
        }
    }

    func dismiss() {
        guard let panel, isShowing else { return }
        isShowing = false
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.25
            panel.animator().alphaValue = 0
            panel.animator().setFrame(panel.frame.offsetBy(dx: 0, dy: 10), display: true)
        }, completionHandler: {
            panel.orderOut(nil)
        })
    }

    private func makePanel() -> ReminderPanel {
        let panel = ReminderPanel(contentRect: NSRect(x: 0, y: 0, width: Self.width, height: 200),
                                  styleMask: [.borderless, .nonactivatingPanel],
                                  backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = true
        // Above normal windows (and full-screen apps), just under the island.
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.appearance = NSAppearance(named: .darkAqua)
        return panel
    }
}

/// Non-activating, but clickable.
final class ReminderPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

private struct ReminderCardView: View {
    let points: [String]
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                Image(systemName: "heart.text.square.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.pink.opacity(0.9))
                Text("Reminder")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.6))
                Spacer()
            }

            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(points.enumerated()), id: \.offset) { index, point in
                    HStack(alignment: .top, spacing: 10) {
                        Text("\(index + 1)")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(.black)
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(.white.opacity(0.85)))
                        Text(point)
                            .padding(.top, 1)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            HStack {
                Spacer()
                Button(action: onDismiss) {
                    Text("Got it")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(.white))
                }
                .buttonStyle(PressScaleButtonStyle())
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: ReminderCardController.width, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color.black.opacity(0.94))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(.white.opacity(0.12), lineWidth: 1)
        )
    }
}
