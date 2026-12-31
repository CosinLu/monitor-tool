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

    private var cachedClient: CFTypeRef?
    private var cachedServices: CFArray?

    func readTemperature() -> TemperatureReading? {
        if cachedClient == nil || cachedServices == nil {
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
            cachedClient = client
            cachedServices = services
        }

        guard let services = cachedServices else { return nil }

        let count = CFArrayGetCount(services)
        var sum: Double = 0
        var minTemp = Double.greatestFiniteMagnitude
        var maxTemp = -Double.greatestFiniteMagnitude
        var validCount = 0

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
                sum += celsius
                if celsius < minTemp { minTemp = celsius }
                if celsius > maxTemp { maxTemp = celsius }
                validCount += 1
            }
        }

        guard validCount > 0 else {
            cachedClient = nil
            cachedServices = nil
            return nil
        }

        let average = sum / Double(validCount)
        return TemperatureReading(
            averageCelsius: average,
            minimumCelsius: minTemp,
            maximumCelsius: maxTemp,
            source: "Apple Silicon HID",
            sensorCount: validCount
        )
    }
}
