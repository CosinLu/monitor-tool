import CoreFoundation
import Foundation
import IOKit

@_silgen_name("IOHIDEventSystemClientCreate")
private func IOHIDEventSystemClientCreate(_ allocator: CFAllocator?) -> Unmanaged<CFTypeRef>?

@_silgen_name("IOHIDEventSystemClientSetMatching")
private func IOHIDEventSystemClientSetMatching(
    _ client: CFTypeRef,
    _ matching: CFDictionary
)

@_silgen_name("IOHIDEventSystemClientCopyServices")
private func IOHIDEventSystemClientCopyServices(_ client: CFTypeRef) -> Unmanaged<CFArray>?

@_silgen_name("IOHIDServiceClientCopyEvent")
private func IOHIDServiceClientCopyEvent(
    _ service: CFTypeRef,
    _ type: Int64,
    _ options: Int32,
    _ timestamp: Int64
) -> Unmanaged<CFTypeRef>?

@_silgen_name("IOHIDEventGetFloatValue")
private func IOHIDEventGetFloatValue(_ event: CFTypeRef, _ field: Int32) -> Double

final class HIDTemperatureMonitor: @unchecked Sendable {
    private enum HID {
        static let eventTypeTemperature: Int64 = 15
        static let temperatureField: Int32 = Int32((15 << 16) | 0)
        static let appleVendorUsagePage = 0xff00
        static let temperatureSensorUsage = 5
    }

    func readTemperature() -> TemperatureReading? {
        guard let client = IOHIDEventSystemClientCreate(kCFAllocatorDefault)?.takeRetainedValue() else {
            return nil
        }

        let matching: [String: Any] = [
            "PrimaryUsagePage": HID.appleVendorUsagePage,
            "PrimaryUsage": HID.temperatureSensorUsage
        ]
        IOHIDEventSystemClientSetMatching(client, matching as CFDictionary)

        guard let services = IOHIDEventSystemClientCopyServices(client)?.takeRetainedValue() else {
            return nil
        }

        let count = CFArrayGetCount(services)
        var temperatures: [Double] = []
        temperatures.reserveCapacity(count)

        for index in 0..<count {
            guard let rawService = CFArrayGetValueAtIndex(services, index) else { continue }
            let service = Unmanaged<CFTypeRef>.fromOpaque(rawService).takeUnretainedValue()
            guard let event = IOHIDServiceClientCopyEvent(
                service,
                HID.eventTypeTemperature,
                0,
                0
            )?.takeRetainedValue() else {
                continue
            }

            let celsius = IOHIDEventGetFloatValue(event, HID.temperatureField)
            if celsius > 0, celsius < 130 {
                temperatures.append(celsius)
            }
        }

        guard !temperatures.isEmpty else { return nil }
        let average = temperatures.reduce(0, +) / Double(temperatures.count)
        return TemperatureReading(
            averageCelsius: average,
            minimumCelsius: temperatures.min() ?? average,
            maximumCelsius: temperatures.max() ?? average,
            source: "Apple Silicon HID",
            sensorCount: temperatures.count
        )
    }
}
