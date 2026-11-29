import AppKit
import Darwin

/// Reads CPU / RAM / disk usage via mach + FileManager. No private APIs.
final class SystemMonitor {
    private var prev: (user: UInt32, system: UInt32, idle: UInt32, nice: UInt32)?

    func cpuPercent() -> Double {
        var size = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.stride
            / MemoryLayout<integer_t>.stride)
        var info = host_cpu_load_info()
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(size)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &size)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        let user = info.cpu_ticks.0, system = info.cpu_ticks.1
        let idle = info.cpu_ticks.2, nice = info.cpu_ticks.3
        defer { prev = (user, system, idle, nice) }
        guard let p = prev else { return 0 }
        let du = Double(user &- p.user), ds = Double(system &- p.system)
        let dn = Double(nice &- p.nice), di = Double(idle &- p.idle)
        let total = du + ds + dn + di
        return total > 0 ? (du + ds + dn) / total * 100 : 0
    }

    func ram() -> (used: Double, total: Double) {
        let total = Double(ProcessInfo.processInfo.physicalMemory) / 1e9
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride
            / MemoryLayout<integer_t>.stride)
        let r = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard r == KERN_SUCCESS else { return (0, total) }
        let page = Double(vm_kernel_page_size)
        let used = (Double(stats.active_count) + Double(stats.wire_count)
            + Double(stats.compressor_page_count)) * page / 1e9
        return (used, total)
    }

    // Disk-free moves slowly; cache it ~30s so the 2s stats poll doesn't stat the
    // filesystem every tick.
    private static var diskCache: (value: Double, at: Date)?
    func diskFreeGB() -> Double {
        if let c = Self.diskCache, Date().timeIntervalSince(c.at) < 30 { return c.value }
        guard let a = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory()),
              let free = (a[.systemFreeSize] as? NSNumber)?.doubleValue else { return Self.diskCache?.value ?? 0 }
        let v = free / 1e9
        Self.diskCache = (v, Date())
        return v
    }

    /// "CPU 12%   RAM 9.8/16 GB   Disk 212 GB free"
    func summary() -> String {
        let cpu = cpuPercent()
        let (used, total) = ram()
        let disk = diskFreeGB()
        return String(format: "CPU %2.0f%%    RAM %.1f/%.0f GB    Disk %.0f GB free",
                      cpu, used, total, disk)
    }
}
