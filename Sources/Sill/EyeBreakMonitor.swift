import CoreGraphics
import Foundation

/// The 20-20-20 rule: after every 20 minutes of actually using the Mac, look
/// at something about 20 feet (≈6 m) away for 20 seconds.
///
/// "Actually using" is measured, not assumed: every 30 s this reads how long
/// it's been since the last keyboard/mouse/trackpad input (a public
/// CoreGraphics call, no permission needed). Time only counts while you've
/// touched something in the last minute, and walking away for 5 minutes or
/// more counts as a break and resets the clock. So watching a film without
/// touching anything, or stepping away, never triggers it.
final class EyeBreakMonitor {
    /// Fired when a break is due.
    var onBreakDue: (() -> Void)?
    /// Asked right before firing; return false to skip (e.g. while a timer
    /// break is already running) — the clock resets either way.
    var shouldRemind: (() -> Bool)?

    static let breakSeconds: TimeInterval = 20

    private let interval: TimeInterval = 20 * 60
    private let tick: TimeInterval = 30
    private let activeThreshold: TimeInterval = 60
    private let restThreshold: TimeInterval = 5 * 60

    private var activeSeconds: TimeInterval = 0
    private var timer: Timer?

    func start() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: tick, repeats: true) { [weak self] _ in self?.check() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        activeSeconds = 0
    }

    /// Call after any real rest (e.g. a timer break) to restart the clock.
    func reset() { activeSeconds = 0 }

    private func check() {
        let idle = Self.secondsSinceLastInput()
        if idle >= restThreshold {
            activeSeconds = 0
            return
        }
        if idle < activeThreshold {
            activeSeconds += tick
        }
        guard activeSeconds >= interval else { return }
        activeSeconds = 0
        if shouldRemind?() ?? true {
            onBreakDue?()
        }
    }

    /// `~0` is CoreGraphics' "any input event" type (kCGAnyInputEventType).
    static func secondsSinceLastInput() -> TimeInterval {
        guard let anyInput = CGEventType(rawValue: ~0) else { return 0 }
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
    }
}
