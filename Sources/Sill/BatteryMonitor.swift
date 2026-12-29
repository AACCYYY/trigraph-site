import Foundation
import IOKit.ps
import Combine

final class BatteryMonitor: ObservableObject {
    @Published private(set) var percentage: Int?
    @Published private(set) var isCharging: Bool = false
    /// Minutes until full (charging) or empty (discharging), or nil if
    /// there's no battery or the estimate isn't ready yet. IOKit reports -1
    /// while it's still "calculating" — that's converted to nil here, not to
    /// a nonsense negative number.
    @Published private(set) var timeRemainingMinutes: Int?
    /// How many charge cycles the battery has been through — buried four
    /// clicks deep in System Settings normally (About This Mac > System
    /// Report > Power), which is roughly why nobody checks it. Read from a
    /// different, lower-level IOKit surface than percentage/charging above
    /// — the IOKit *registry* (`AppleSmartBattery`'s own reported
    /// properties), not the higher-level Power Sources API those use, since
    /// cycle count and capacity aren't exposed there at all.
    @Published private(set) var cycleCount: Int?
    /// Current maximum charge capacity as a percentage of the battery's
    /// original design capacity — the actual "battery health" number.
    /// Computed as a straight ratio of whatever `MaxCapacity` and
    /// `DesignCapacity` report, deliberately not assuming either is a raw
    /// percentage or an absolute mAh figure specifically: Apple's reported
    /// units for these two keys have differed across hardware generations,
    /// but a plain ratio between them lands on the right percentage either
    /// way, since both values come from the same battery and are reported
    /// in whatever units they're reported in consistently with each other.
    @Published private(set) var maxCapacityPercent: Int?

    /// Fires the moment charging state actually changes (plugged in /
    /// unplugged) — not on every poll. Never fires on the very first read at
    /// launch, since "just plugged in" shouldn't be true just because the app
    /// started.
    var onChargingChanged: ((Bool) -> Void)?

    /// Fires once as the level crosses DOWN through 20%, 10%, 5%, or 1%
    /// while discharging — the threshold just crossed is passed through.
    /// Same "never on the very first read" reasoning as `onChargingChanged`:
    /// if the battery was already at 15% before Sill started watching,
    /// firing "just crossed 20%" at launch would imply a transition that
    /// didn't actually just happen.
    var onLowBattery: ((Int) -> Void)?
    /// Fires once as the level crosses UP through 80% while charging — the
    /// same number Apple's own Optimized Battery Charging uses as roughly
    /// "good enough, fine to unplug."
    var onOptimalChargeReached: (() -> Void)?

    private var timer: Timer?
    private var runLoopSource: CFRunLoopSource?
    private var lastKnownCharging: Bool?
    private var lastKnownPercentage: Int?

    /// The C callback IOKit calls on any power source change. No captures
    /// allowed — it has to be convertible to a bare C function pointer — so
    /// the instance comes back through the context pointer instead.
    private static let ioKitCallback: IOPowerSourceCallbackType = { context in
        guard let context else { return }
        Unmanaged<BatteryMonitor>.fromOpaque(context).takeUnretainedValue().read()
    }

    func start() {
        read()
        readBatteryHealth()

        // Instant, event-driven: IOKit calls back the moment anything about
        // power sources changes, which is what makes the charging popout
        // feel immediate rather than waiting for the next poll.
        let context = Unmanaged.passUnretained(self).toOpaque()
        if let source = IOPSNotificationCreateRunLoopSource(Self.ioKitCallback, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .defaultMode)
            runLoopSource = source
        }

        // Kept as a safety net alongside the notification above, not instead
        // of it — cheap insurance in case the notification is ever missed
        // (a sleep/wake edge case, for instance).
        let t = Timer(timeInterval: 20, repeats: true) { [weak self] _ in
            self?.read()
            self?.readBatteryHealth()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), runLoopSource, .defaultMode)
        }
        runLoopSource = nil
    }

    /// Reads from the `AppleSmartBattery` IOKit registry entry directly —
    /// a genuinely different IOKit surface than `IOPSCopyPowerSourcesInfo`
    /// used in `read()` above, since cycle count and capacity aren't
    /// exposed through the higher-level Power Sources API at all. This
    /// service name has been consistent across both Intel and Apple
    /// Silicon Macs — flagged here as the one piece of this genuinely
    /// worth confirming on the actual hardware, since I can't run this
    /// myself to verify it directly.
    private func readBatteryHealth() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else {
            cycleCount = nil
            maxCapacityPercent = nil
            return
        }
        defer { IOObjectRelease(service) }

        if let ref = IORegistryEntryCreateCFProperty(service, "CycleCount" as CFString, kCFAllocatorDefault, 0) {
            cycleCount = ref.takeRetainedValue() as? Int
        } else {
            cycleCount = nil
        }

        func read(_ key: String) -> Int? {
            IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Int
        }
        maxCapacityPercent = Self.health(design: read("DesignCapacity"), nominal: read("NominalChargeCapacity"),
                                         rawMax: read("AppleRawMaxCapacity"), max: read("MaxCapacity"))
    }

    /// Battery health in percent, or nil rather than a number that can't be
    /// right. On Apple chips `MaxCapacity` is itself a percentage (always
    /// 100), so the real capacity, in mAh, comes from the other two keys.
    static func health(design: Int?, nominal: Int?, rawMax: Int?, max: Int?) -> Int? {
        guard let design, design > 0 else { return nil }
        guard let capacity = [nominal, rawMax, max].compactMap({ $0 }).first(where: { $0 > 100 }) else { return nil }
        let percent = Int((Double(capacity) / Double(design) * 100).rounded())
        return percent < 10 ? nil : min(percent, 100)
    }

    private func read() {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef]
        else {
            percentage = nil
            timeRemainingMinutes = nil
            return
        }

        for source in sources {
            guard let info = IOPSGetPowerSourceDescription(snapshot, source)?
                .takeUnretainedValue() as? [String: Any] else { continue }
            guard let current = info[kIOPSCurrentCapacityKey] as? Int,
                  let max = info[kIOPSMaxCapacityKey] as? Int, max > 0 else { continue }

            percentage = Int((Double(current) / Double(max) * 100).rounded())
            let state = info[kIOPSPowerSourceStateKey] as? String
            isCharging = (state == kIOPSACPowerValue)

            if let lastKnownCharging, lastKnownCharging != isCharging {
                onChargingChanged?(isCharging)
            }
            lastKnownCharging = isCharging

            if let lastKnownPercentage, let pct = percentage {
                checkThresholds(previous: lastKnownPercentage, current: pct)
            }
            lastKnownPercentage = percentage

            let key = isCharging ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey
            if let minutes = info[key] as? Int, minutes > 0 {
                timeRemainingMinutes = minutes
            } else {
                timeRemainingMinutes = nil
            }
            return
        }
        // Desktop Mac with no battery.
        percentage = nil
        timeRemainingMinutes = nil
    }

    private static let lowBatteryThresholds = [20, 10, 5, 1]
    private static let optimalChargeThreshold = 80

    /// Pure crossing detection — compares `previous` against `current`
    /// directly rather than tracking a separate "already announced" set.
    /// This self-resets naturally: once the level has dropped below a
    /// threshold, `previous` is also below it on the next poll, so the
    /// crossing condition can't fire again without actually crossing back
    /// upward first. No explicit reset logic needed anywhere for this.
    private func checkThresholds(previous: Int, current: Int) {
        if isCharging {
            if current >= Self.optimalChargeThreshold, previous < Self.optimalChargeThreshold {
                onOptimalChargeReached?()
            }
        } else {
            for threshold in Self.lowBatteryThresholds {
                if current <= threshold, previous > threshold {
                    onLowBattery?(threshold)
                }
            }
        }
    }
}
