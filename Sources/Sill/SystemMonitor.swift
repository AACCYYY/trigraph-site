import Foundation
import Combine

/// CPU and memory usage — genuinely not in the menu bar or Control Center by
/// default; Activity Monitor, or a dedicated third-party menu-bar app, is
/// the usual way to see this at a glance. Built on the raw Mach
/// `host_statistics`/`host_statistics64` APIs — confirmed via search before
/// writing any of this, not assumed: an Apple DTS engineer directly
/// confirmed on the developer forums that these are genuinely public API,
/// despite living in the less-visible Mach/BSD layer rather than Apple's
/// standard documentation, and several real, working non-sandboxed macOS
/// menu-bar monitors are built on exactly this same surface. Works without
/// any special entitlement here for the same reason IOKit battery access
/// already does — this app has sandboxing disabled.
///
/// This is the single riskiest piece of code added in this session: raw
/// Mach struct/pointer interop is notoriously easy to get subtly wrong in
/// Swift, and there is no way for me to compile-test it in this
/// environment. Type names here (`host_cpu_load_info_data_t`,
/// `vm_statistics64_data_t`) were matched against a real, working
/// reference implementation found during research rather than guessed at,
/// but this is genuinely the piece most worth checking first if something
/// doesn't build.
final class SystemMonitor: ObservableObject {
    @Published private(set) var cpuUsagePercent: Int?
    @Published private(set) var memoryUsagePercent: Int?

    private var timer: Timer?
    /// CPU usage isn't a single instantaneous reading the way memory is —
    /// `host_statistics` returns cumulative tick counts since boot, so
    /// usage has to be computed as the delta between two consecutive
    /// reads, not from the raw numbers on their own. Nil until the second
    /// read, which is why `cpuUsagePercent` stays nil for the first ~3
    /// seconds after `start()`.
    private var previousCPUTicks: host_cpu_load_info_data_t?

    func start() {
        guard timer == nil else { return }
        read()
        // 3 seconds — frequent enough to feel current for something as
        // fast-moving as CPU load, without polling so often it becomes its
        // own measurable cost.
        let t = Timer(timeInterval: 3, repeats: true) { [weak self] _ in self?.read() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func read() {
        readCPU()
        readMemory()
    }

    private func readCPU() {
        var info = host_cpu_load_info_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size
        )
        let result = withUnsafeMutablePointer(to: &info) { pointer -> kern_return_t in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPointer in
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, intPointer, &count)
            }
        }
        guard result == KERN_SUCCESS else { return }

        defer { previousCPUTicks = info }
        guard let previous = previousCPUTicks else { return }

        // Standard Mach CPU state indices: user=0, system=1, idle=2, nice=3.
        // `cpu_ticks` is a fixed-size C array in the underlying struct,
        // which Swift imports as a tuple — `.0`/`.1`/`.2`/`.3` are the
        // correct way to address tuple elements here, not array subscripts.
        let userDelta = Double(info.cpu_ticks.0 &- previous.cpu_ticks.0)
        let systemDelta = Double(info.cpu_ticks.1 &- previous.cpu_ticks.1)
        let idleDelta = Double(info.cpu_ticks.2 &- previous.cpu_ticks.2)
        let niceDelta = Double(info.cpu_ticks.3 &- previous.cpu_ticks.3)
        let totalDelta = userDelta + systemDelta + idleDelta + niceDelta
        guard totalDelta > 0 else { return }

        let busyDelta = userDelta + systemDelta + niceDelta
        cpuUsagePercent = Int((busyDelta / totalDelta * 100).rounded())
    }

    private func readMemory() {
        var stats = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size
        )
        let result = withUnsafeMutablePointer(to: &stats) { pointer -> kern_return_t in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPointer in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, intPointer, &count)
            }
        }
        guard result == KERN_SUCCESS else { return }

        let pageSize = UInt64(vm_kernel_page_size)
        // The same sum as "Memory Used" in Activity Monitor: what apps hold,
        // what the system has locked, and what's compressed. Files macOS keeps
        // in spare memory don't count, because it hands that back on demand.
        let apps = UInt64(stats.internal_page_count) - min(UInt64(stats.purgeable_count), UInt64(stats.internal_page_count))
        let used = (apps + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)) * pageSize
        let total = ProcessInfo.processInfo.physicalMemory
        guard total > 0 else { return }

        memoryUsagePercent = min(100, Int((Double(used) / Double(total) * 100).rounded()))
    }
}
