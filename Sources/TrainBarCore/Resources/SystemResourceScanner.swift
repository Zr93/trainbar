import Darwin
import Foundation
import IOKit
import IOKit.hidsystem

/// The qualitative thermal state reported by `ProcessInfo`.
///
/// This is not a temperature reading and must not be formatted as degrees
/// Celsius.  `nil` means that the OS did not expose a known state.
public enum SystemThermalState: String, Codable, CaseIterable, Hashable, Sendable {
    case nominal
    case fair
    case serious
    case critical
}

/// A lightweight host-resource sample for the pinned resource strip.
///
/// `cpuPercent` is whole-machine utilisation normalised to 0...100.  It is
/// computed from a delta between two host tick samples, so the first sample
/// may have a `nil` CPU value.  This is deliberately separate from
/// `TrainingRunSnapshot.cpuPercent`, which retains `ps`'s raw per-process
/// multi-core percentage and may therefore exceed 100.
public struct SystemResourceSnapshot: Codable, Hashable, Sendable {
    public var timestamp: Date
    public var cpuPercent: Double?
    public var memoryPercent: Double?
    /// Apple Silicon AGX utilisation when the read-only IOKit property is
    /// present.  Intel and unsupported macOS configurations remain `nil`.
    public var gpuPercent: Double?
    /// Hottest available Apple Silicon CPU/GPU/SoC sensor, in degrees Celsius.
    /// Unsupported hardware remains `nil` rather than using an estimate.
    public var temperatureCelsius: Double?
    /// The qualitative OS thermal-pressure state complements the sensor value.
    public var thermalState: SystemThermalState?

    public init(
        timestamp: Date = Date(),
        cpuPercent: Double? = nil,
        memoryPercent: Double? = nil,
        gpuPercent: Double? = nil,
        temperatureCelsius: Double? = nil,
        thermalState: SystemThermalState? = nil
    ) {
        self.timestamp = timestamp
        self.cpuPercent = cpuPercent
        self.memoryPercent = memoryPercent
        self.gpuPercent = gpuPercent
        self.temperatureCelsius = temperatureCelsius
        self.thermalState = thermalState
    }
}

/// Collects host resources without spawning helper commands or requiring
/// root/sudo.  The scanner is safe to call from the utility task used by
/// `RunStore`; its only mutable state is the previous CPU tick sample.
public final class SystemResourceScanner: @unchecked Sendable {
    private struct CPUTicks: Sendable {
        var user: UInt64
        var system: UInt64
        var nice: UInt64
        var idle: UInt64

        var total: UInt64 { user + system + nice + idle }
        var busy: UInt64 { user + system + nice }
    }

    private let lock = NSLock()
    private var previousCPUTicks: CPUTicks?
    private let temperatureSampler = AppleSiliconTemperatureSampler()

    public init() {}

    /// Returns one non-throwing host sample.  Individual fields stay optional
    /// when the corresponding OS interface is unavailable.
    public func scan() -> SystemResourceSnapshot {
        let cpuPercent = sampleCPUPercent()
        return SystemResourceSnapshot(
            cpuPercent: cpuPercent,
            memoryPercent: Self.sampleMemoryPercent(),
            gpuPercent: Self.sampleGPUPercent(),
            temperatureCelsius: temperatureSampler?.sampleHottestChipTemperature(),
            thermalState: Self.sampleThermalState()
        )
    }

    private func sampleCPUPercent() -> Double? {
        guard let current = Self.readCPUTicks() else { return nil }

        lock.lock()
        let previous = previousCPUTicks
        previousCPUTicks = current
        lock.unlock()

        guard let previous else { return nil }
        let totalDelta = current.total >= previous.total
            ? current.total - previous.total
            : 0
        let busyDelta = current.busy >= previous.busy
            ? current.busy - previous.busy
            : 0
        guard totalDelta > 0 else { return nil }
        let percentage = (Double(busyDelta) / Double(totalDelta)) * 100
        guard percentage.isFinite else { return nil }
        return min(max(percentage, 0), 100)
    }

    private static func readCPUTicks() -> CPUTicks? {
        var processorCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        let result = host_processor_info(
            mach_host_self(),
            PROCESSOR_CPU_LOAD_INFO,
            &processorCount,
            &info,
            &infoCount
        )
        guard result == KERN_SUCCESS, let info else { return nil }

        let allocationSize = MemoryLayout<integer_t>.stride * Int(infoCount)
        defer {
            vm_deallocate(
                mach_task_self_,
                vm_address_t(bitPattern: info),
                vm_size_t(allocationSize)
            )
        }

        let stateCount = Int(CPU_STATE_MAX)
        let requiredCount = Int(processorCount) * stateCount
        guard requiredCount > 0, requiredCount <= Int(infoCount) else { return nil }

        let values = UnsafeBufferPointer(start: info, count: Int(infoCount))
        var totals = [UInt64](repeating: 0, count: stateCount)
        for processor in 0..<Int(processorCount) {
            let base = processor * stateCount
            for state in 0..<stateCount {
                let value = values[base + state]
                if value > 0 { totals[state] += UInt64(value) }
            }
        }

        let idleIndex = Int(CPU_STATE_IDLE)
        guard stateCount > idleIndex else { return nil }
        return CPUTicks(
            user: totals[Int(CPU_STATE_USER)],
            system: totals[Int(CPU_STATE_SYSTEM)],
            nice: totals[Int(CPU_STATE_NICE)],
            idle: totals[idleIndex]
        )
    }

    private static func sampleMemoryPercent() -> Double? {
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride
        )
        var statistics = vm_statistics64_data_t()
        let result = withUnsafeMutablePointer(to: &statistics) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }

        let pageSize = Double(getpagesize())
        let totalPages = Double(ProcessInfo.processInfo.physicalMemory) / pageSize
        guard totalPages > 0, totalPages.isFinite else { return nil }

        // Active + wired + compressed is a stable physical-memory-used
        // approximation.  Inactive/cache pages are available for reclaim and
        // are intentionally not counted as resident pressure here.
        let usedPages = Double(statistics.active_count)
            + Double(statistics.wire_count)
            + Double(statistics.compressor_page_count)
        let percentage = (usedPages / totalPages) * 100
        guard percentage.isFinite else { return nil }
        return min(max(percentage, 0), 100)
    }

    private static func sampleThermalState() -> SystemThermalState? {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return .nominal
        case .fair: return .fair
        case .serious: return .serious
        case .critical: return .critical
        @unknown default: return nil
        }
    }

    /// Reads the documented read-only AGX PerformanceStatistics registry
    /// property.  It is cheap, does not spawn `ioreg`, and requires no
    /// privileges.  If AGX or the property is absent, GPU utilisation is
    /// intentionally unavailable instead of being inferred or fabricated.
    private static func sampleGPUPercent() -> Double? {
        guard let matching = IOServiceMatching("AGXAccelerator") else { return nil }
        let service = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }

        let key = "PerformanceStatistics" as CFString
        guard let property = IORegistryEntryCreateCFProperty(
            service,
            key,
            kCFAllocatorDefault,
            0
        )?.takeRetainedValue() as? [String: Any] else { return nil }

        let keys = ["Device Utilization %", "Renderer Utilization %"]
        for key in keys {
            guard let number = property[key] as? NSNumber else { continue }
            let value = number.doubleValue
            guard value.isFinite else { return nil }
            return min(max(value, 0), 100)
        }
        return nil
    }
}

/// Reads Apple Silicon's HID temperature events without spawning a process,
/// requesting administrator privileges, or adding a package dependency.
///
/// Apple changes sensor names between chip generations, so TrainBar selects
/// the hottest valid CPU/GPU/SoC/PMU die reading instead of depending on a
/// model-specific key. The two event functions are resolved dynamically
/// because they are exported by IOKit but are not exposed to Swift by the
/// public macOS SDK headers. Failure at any point simply makes temperature
/// unavailable; monitoring must never affect a training process.
private final class AppleSiliconTemperatureSampler: @unchecked Sendable {
    private typealias CopyEvent = @convention(c) (
        IOHIDServiceClient?, Int64, Int32, Int64
    ) -> Unmanaged<CFTypeRef>?
    private typealias GetFloatValue = @convention(c) (CFTypeRef?, UInt32) -> Double
    private typealias CreateClient = @convention(c) (
        CFAllocator?
    ) -> IOHIDEventSystemClient?
    private typealias SetMatching = @convention(c) (
        IOHIDEventSystemClient?, CFDictionary?
    ) -> Void

    private let libraryHandle: UnsafeMutableRawPointer
    private let client: IOHIDEventSystemClient
    private let services: [IOHIDServiceClient]
    private let copyEvent: CopyEvent
    private let getFloatValue: GetFloatValue

    init?() {
        guard let handle = dlopen(
            "/System/Library/Frameworks/IOKit.framework/IOKit",
            RTLD_LAZY
        ) else { return nil }

        guard let copyEventSymbol = dlsym(handle, "IOHIDServiceClientCopyEvent"),
              let getFloatSymbol = dlsym(handle, "IOHIDEventGetFloatValue"),
              let createClientSymbol = dlsym(handle, "IOHIDEventSystemClientCreate"),
              let setMatchingSymbol = dlsym(handle, "IOHIDEventSystemClientSetMatching")
        else {
            dlclose(handle)
            return nil
        }

        let copyEvent = unsafeBitCast(copyEventSymbol, to: CopyEvent.self)
        let getFloatValue = unsafeBitCast(getFloatSymbol, to: GetFloatValue.self)
        let createClient = unsafeBitCast(createClientSymbol, to: CreateClient.self)
        let setMatching = unsafeBitCast(setMatchingSymbol, to: SetMatching.self)
        guard let client = createClient(kCFAllocatorDefault) else {
            dlclose(handle)
            return nil
        }

        // Apple Silicon temperature services use the vendor-defined sensor
        // usage page 0xFF00 and temperature usage 5.
        setMatching(client, [
            "PrimaryUsagePage": 0xFF00,
            "PrimaryUsage": 5,
        ] as CFDictionary)
        guard let copied = IOHIDEventSystemClientCopyServices(client) else {
            dlclose(handle)
            return nil
        }
        let services = copied as [AnyObject]
        guard !services.isEmpty else {
            dlclose(handle)
            return nil
        }

        self.libraryHandle = handle
        self.client = client
        self.services = services.map { unsafeDowncast($0, to: IOHIDServiceClient.self) }
        self.copyEvent = copyEvent
        self.getFloatValue = getFloatValue
    }

    deinit {
        dlclose(libraryHandle)
    }

    func sampleHottestChipTemperature() -> Double? {
        services.compactMap { service -> Double? in
            guard let product = IOHIDServiceClientCopyProperty(
                service,
                "Product" as CFString
            ) as? String,
            Self.isChipTemperatureSensor(product),
            let event = copyEvent(service, 15, 0, 0)?.takeRetainedValue()
            else { return nil }

            let value = getFloatValue(event, 983_040)
            guard value.isFinite, (0...130).contains(value) else { return nil }
            return value
        }.max()
    }

    private static func isChipTemperatureSensor(_ product: String) -> Bool {
        let name = product.lowercased()
        guard !name.contains("tcal"),
              !name.contains("battery"),
              !name.contains("nand")
        else { return false }

        return name.contains("mtr temp sensor")
            || name.contains("soc die temp")
            || name.hasPrefix("pmu tdev")
            || name.hasPrefix("pmu tdie")
            || name.hasPrefix("pmu tp")
    }
}
