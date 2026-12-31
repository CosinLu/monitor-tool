import Cocoa
import SwiftUI

@MainActor
final class ProcessDetailsPanelController: NSObject, ObservableObject, NSWindowDelegate {
    private let sampler: MetricsSampler
    private var window: NSWindow?

    init(sampler: MetricsSampler) {
        self.sampler = sampler
        super.init()
    }

    func show(sortMode: ProcessSortMode, near parentFrame: NSRect? = nil) {
        sampler.loadProcessDetails(sortMode: sortMode)

        let window = makeWindowIfNeeded()
        window.title = title(for: sortMode)
        if !window.isVisible {
            position(window, near: parentFrame)
        }
        if window.isMiniaturized {
            window.deminiaturize(nil)
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func close() {
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        sampler.clearProcessDetails()
    }

    private func title(for sortMode: ProcessSortMode) -> String {
        switch sortMode {
        case .cpu: return "CPU 占用详情"
        case .memory: return "内存占用详情"
        }
    }

    private func makeWindowIfNeeded() -> NSWindow {
        if let window {
            return window
        }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 360, height: 440),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.minSize = NSSize(width: 320, height: 340)
        window.maxSize = NSSize(width: 560, height: 800)
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.delegate = self

        let rootView = ProcessDetailsView()
            .environmentObject(sampler)

        window.contentViewController = NSHostingController(rootView: rootView)
        self.window = window
        return window
    }

    private func position(_ window: NSWindow, near parentFrame: NSRect?) {
        let screenFrame = (parentFrame.flatMap { frame in
            NSScreen.screens.first { $0.visibleFrame.intersects(frame) }
        } ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame
        let visibleFrame = screenFrame ?? .zero
        let windowSize = window.frame.size

        let proposedOrigin: NSPoint
        if let parentFrame {
            let rightX = parentFrame.maxX + 12
            let leftX = parentFrame.minX - windowSize.width - 12
            let x = (rightX + windowSize.width <= visibleFrame.maxX - 8) ? rightX : leftX
            proposedOrigin = NSPoint(
                x: x,
                y: parentFrame.maxY - windowSize.height
            )
        } else {
            proposedOrigin = NSPoint(
                x: visibleFrame.midX - windowSize.width / 2,
                y: visibleFrame.midY - windowSize.height / 2
            )
        }

        let x = min(max(proposedOrigin.x, visibleFrame.minX + 8), visibleFrame.maxX - windowSize.width - 8)
        let y = min(max(proposedOrigin.y, visibleFrame.minY + 8), visibleFrame.maxY - windowSize.height - 8)
        window.setFrameOrigin(NSPoint(x: x, y: y))
    }
}
