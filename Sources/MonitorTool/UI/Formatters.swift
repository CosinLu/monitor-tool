import AppKit
import Darwin
import Foundation

enum Formatters {
    static func memoryString(_ bytes: UInt64) -> String {
        let gib: Double = 1_073_741_824
        let mib: Double = 1_048_576
        let kib: Double = 1_024
        let value = Double(bytes)

        if value >= gib {
            let gb = value / gib
            return gb >= 10 ? String(format: "%.1f GB", gb) : String(format: "%.2f GB", gb)
        } else if value >= mib {
            let mb = value / mib
            return mb >= 100 ? String(format: "%.0f MB", mb) : String(format: "%.1f MB", mb)
        } else if value >= kib {
            return String(format: "%.0f KB", value / kib)
        } else {
            return "\(bytes) B"
        }
    }

    static func clockTimeString(_ date: Date) -> String {
        var timestamp = time_t(date.timeIntervalSince1970)
        var tmValue = tm()
        localtime_r(&timestamp, &tmValue)
        return String(format: "%02d:%02d:%02d", tmValue.tm_hour, tmValue.tm_min, tmValue.tm_sec)
    }

    static func releaseUnusedMemory() {
        _ = malloc_zone_pressure_relief(nil, 0)
    }
}

enum VectorIcons {
    static func menuBarECGImage() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            let path = NSBezierPath()
            path.lineWidth = 1.6
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            path.move(to: NSPoint(x: 1.2, y: 9.0))
            path.line(to: NSPoint(x: 4.5, y: 9.0))
            path.line(to: NSPoint(x: 6.4, y: 14.5))
            path.line(to: NSPoint(x: 9.0, y: 3.5))
            path.line(to: NSPoint(x: 11.4, y: 11.8))
            path.line(to: NSPoint(x: 13.4, y: 9.0))
            path.line(to: NSPoint(x: 16.8, y: 9.0))
            NSColor.black.setStroke()
            path.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }

    static func drawDot(in rect: NSRect, color: NSColor) {
        color.setFill()
        NSBezierPath(ovalIn: rect).fill()
    }

    static func drawHeart(in rect: NSRect, color: NSColor) {
        let w = rect.width
        let h = rect.height
        let x = rect.minX
        let y = rect.minY
        let path = NSBezierPath()
        path.move(to: NSPoint(x: x + w * 0.5, y: y + h * 0.88))
        path.curve(
            to: NSPoint(x: x + w * 0.08, y: y + h * 0.35),
            controlPoint1: NSPoint(x: x + w * 0.20, y: y + h * 0.68),
            controlPoint2: NSPoint(x: x + w * 0.08, y: y + h * 0.52)
        )
        path.curve(
            to: NSPoint(x: x + w * 0.5, y: y + h * 0.28),
            controlPoint1: NSPoint(x: x + w * 0.08, y: y + h * 0.12),
            controlPoint2: NSPoint(x: x + w * 0.38, y: y + h * 0.10)
        )
        path.curve(
            to: NSPoint(x: x + w * 0.92, y: y + h * 0.35),
            controlPoint1: NSPoint(x: x + w * 0.62, y: y + h * 0.10),
            controlPoint2: NSPoint(x: x + w * 0.92, y: y + h * 0.12)
        )
        path.curve(
            to: NSPoint(x: x + w * 0.5, y: y + h * 0.88),
            controlPoint1: NSPoint(x: x + w * 0.92, y: y + h * 0.52),
            controlPoint2: NSPoint(x: x + w * 0.80, y: y + h * 0.68)
        )
        path.close()
        color.setFill()
        path.fill()
    }
}
