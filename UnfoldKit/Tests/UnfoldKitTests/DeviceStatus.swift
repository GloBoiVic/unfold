import Darwin
import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// Heat, power and memory readings for the research probes, so a run on the
/// iPhone (docs/research/iphone-validation.md) records the conditions it ran in.
enum DeviceStatus {
    /// One line: model, OS, thermal state, Low Power Mode and, on the iPhone, battery.
    static func summary() -> String {
        let process = ProcessInfo.processInfo
        var parts = [
            machine(),
            process.operatingSystemVersionString,
            "thermal \(thermal(process.thermalState))",
            "Low Power Mode \(process.isLowPowerModeEnabled ? "on" : "off")",
        ]
        #if os(iOS)
        let device = UIDevice.current
        device.isBatteryMonitoringEnabled = true
        let level = device.batteryLevel < 0 ? "unknown" : "\(Int(device.batteryLevel * 100))%"
        parts.append("battery \(level) \(battery(device.batteryState))")
        #endif
        return parts.joined(separator: ", ")
    }

    /// The highest physical memory footprint the process has reached, in bytes.
    static func peakFootprint() -> Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? Int(info.ledger_phys_footprint_peak) : 0
    }

    private static func machine() -> String {
        var size = 0
        sysctlbyname("hw.machine", nil, &size, nil, 0)
        var name = [CChar](repeating: 0, count: max(size, 1))
        sysctlbyname("hw.machine", &name, &size, nil, 0)
        return String(decoding: name.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    private static func thermal(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: "nominal"
        case .fair: "fair"
        case .serious: "serious"
        case .critical: "critical"
        @unknown default: "unknown"
        }
    }

    #if os(iOS)
    private static func battery(_ state: UIDevice.BatteryState) -> String {
        switch state {
        case .charging: "charging"
        case .full: "full"
        case .unplugged: "unplugged"
        case .unknown: "state unknown"
        @unknown default: "state unknown"
        }
    }
    #endif
}
