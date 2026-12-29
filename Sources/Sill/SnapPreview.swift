import AppKit

/// The highlighted area that shows where Sill will land when it's let go
/// at a side of the screen.
final class SnapPreview {
    private var panel: NSPanel?
    private(set) var rect: NSRect?

    func show(_ target: NSRect, from start: NSRect, below level: NSWindow.Level) {
        guard rect != target else { return }
        let first = rect == nil
        rect = target
        let panel = self.panel ?? make()
        self.panel = panel
        panel.level = NSWindow.Level(rawValue: level.rawValue - 1)
        if first {
            panel.setFrame(start, display: false)
            panel.alphaValue = 0
            panel.orderFrontRegardless()
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.22
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(target, display: true)
            panel.animator().alphaValue = 1
        }
    }

    func hide() {
        guard rect != nil, let panel else { return }
        rect = nil
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.18
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            if self?.rect == nil { panel.orderOut(nil) }
        })
    }

    private func make() -> NSPanel {
        let panel = NotchPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        let view = NSView()
        view.wantsLayer = true
        view.layer?.cornerRadius = 22
        view.layer?.cornerCurve = .continuous
        view.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.24).cgColor
        view.layer?.borderColor = NSColor.controlAccentColor.withAlphaComponent(0.9).cgColor
        view.layer?.borderWidth = 2.5
        panel.contentView = view
        return panel
    }
}
