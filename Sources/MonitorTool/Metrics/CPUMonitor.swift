import Foundation
import MachO

final class CPUMonitor: @unchecked Sendable {
    private var previousCoreTicks: [CoreTicks] = []
    private var currentCoreTicks: [CoreTicks] = []

    func sample() -> CPUStatus {
        var processorCount: natural_t = 0
        var processorInfo: processor_info_array_t?
        var processorInfoCount: mach_msg_type_number_t = 0

        let result = host_processor_info(
            mach_host_self(),
            PROCESSOR_CPU_LOAD_INFO,
            &processorCount,
            &processorInfo,
            &processorInfoCount
        )

        guard result == KERN_SUCCESS,
              let info = processorInfo else {
            return CPUStatus(usagePercent: 0, userPercent: 0, systemPercent: 0, idlePercent: 100)
        }

        defer {
            let size = vm_size_t(processorInfoCount) * vm_size_t(MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), size)
        }

        let coreCount = Int(processorCount)
        currentCoreTicks.removeAll(keepingCapacity: true)
        if currentCoreTicks.capacity < coreCount {
            currentCoreTicks.reserveCapacity(coreCount)
        }

        for i in 0..<coreCount {
            let base = i * Int(CPU_STATE_MAX)
            currentCoreTicks.append(
                CoreTicks(
                    user: UInt32(bitPattern: info[base + Int(CPU_STATE_USER)]),
                    system: UInt32(bitPattern: info[base + Int(CPU_STATE_SYSTEM)]),
                    idle: UInt32(bitPattern: info[base + Int(CPU_STATE_IDLE)]),
                    nice: UInt32(bitPattern: info[base + Int(CPU_STATE_NICE)])
                )
            )
        }

        defer { swap(&previousCoreTicks, &currentCoreTicks) }

        guard !previousCoreTicks.isEmpty, previousCoreTicks.count == currentCoreTicks.count else {
            return CPUStatus(usagePercent: 0, userPercent: 0, systemPercent: 0, idlePercent: 100)
        }

        var userDelta: UInt64 = 0
        var systemDelta: UInt64 = 0
        var idleDelta: UInt64 = 0
        var niceDelta: UInt64 = 0

        for i in 0..<coreCount {
            let prev = previousCoreTicks[i]
            let curr = currentCoreTicks[i]
            userDelta += UInt64(curr.user &- prev.user)
            systemDelta += UInt64(curr.system &- prev.system)
            idleDelta += UInt64(curr.idle &- prev.idle)
            niceDelta += UInt64(curr.nice &- prev.nice)
        }

        let totalDelta = userDelta + systemDelta + idleDelta + niceDelta
        guard totalDelta > 0 else {
            return CPUStatus(usagePercent: 0, userPercent: 0, systemPercent: 0, idlePercent: 100)
        }

        let usage = Double(totalDelta - idleDelta) / Double(totalDelta)
        let user = Double(userDelta + niceDelta) / Double(totalDelta)
        let system = Double(systemDelta) / Double(totalDelta)
        let idle = Double(idleDelta) / Double(totalDelta)

        return CPUStatus(
            usagePercent: usage * 100,
            userPercent: user * 100,
            systemPercent: system * 100,
            idlePercent: idle * 100
        )
    }
}

private struct CoreTicks {
    let user: UInt32
    let system: UInt32
    let idle: UInt32
    let nice: UInt32
}
