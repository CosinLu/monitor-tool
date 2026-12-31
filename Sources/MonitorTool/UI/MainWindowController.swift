import Cocoa
import SwiftUI

@MainActor
final class MainWindowController: NSObject, NSWindowDelegate {
    private let sampler: MetricsSampler
    private let settingsStore: SettingsStore
    private let processDetailsController: ProcessDetailsPanelController
    private let onOpenSettings: () -> Void
    private var window: NSWindow?

    init(
        sampler: MetricsSampler,
        settingsStore: SettingsStore,
        processDetailsController: ProcessDetailsPanelController,
        onOpenSettings: @escaping () -> Void
    ) {
        self.sampler = sampler
        self.settingsStore = settingsStore
        self.processDetailsController = processDetailsController
        self.onOpenSettings = onOpenSettings
        super.init()
    }

    var isVisible: Bool {
        guard let window else { return false }
        return window.isVisible && !window.isMiniaturized
    }

    var isVisibleAndActive: Bool {
        guard let window else { return false }
        return window.isVisible && !window.isMiniaturized && NSApp.isActive && window.isKeyWindow
    }

    func show() {
        let window = makeWindowIfNeeded()
        clampWindowToVisibleScreen(window)
        if window.isMiniaturized {
            window.deminiaturize(nil)
        }
        sampler.setDashboardVisible(true)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func hide() {
        window?.close()
    }

    func toggle() {
        if isVisibleAndActive {
            hide()
        } else {
            show()
        }
    }

    func windowWillClose(_ notification: Notification) {
        sampler.setDashboardVisible(false)
    }

    func windowDidMiniaturize(_ notification: Notification) {
        sampler.setDashboardVisible(false)
    }

    func windowDidDeminiaturize(_ notification: Notification) {
        sampler.setDashboardVisible(true)
    }

    private func makeWindowIfNeeded() -> NSWindow {
        if let window {
            return window
        }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 360, height: 540),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "MonitorTool"
        window.minSize = NSSize(width: 340, height: 420)
        window.maxSize = NSSize(width: 520, height: 860)
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.delegate = self

        let rootView = DashboardView(
            onOpenSettings: { [weak self] in
                self?.onOpenSettings()
            },
            onShowProcessDetails: { [weak self] sortMode in
                guard let self else { return }
                self.processDetailsController.show(
                    sortMode: sortMode,
                    near: self.window?.frame
                )
            }
        )
        .environmentObject(sampler)
        .environmentObject(settingsStore)

        window.contentViewController = NSHostingController(rootView: rootView)

        let autosaveName = NSWindow.FrameAutosaveName("MonitorToolMainWindow")
        if !window.setFrameUsingName(autosaveName) {
            window.center()
        }
        window.setFrameAutosaveName(autosaveName)

        self.window = window
        return window
    }

    private func clampWindowToVisibleScreen(_ window: NSWindow) {
        let frame = window.frame
        let targetScreen = NSScreen.screens.first { $0.visibleFrame.intersects(frame) }
            ?? NSScreen.main
            ?? NSScreen.screens.first
        guard let visibleFrame = targetScreen?.visibleFrame else { return }

        let width = min(frame.width, visibleFrame.width)
        let height = min(frame.height, visibleFrame.height)
        let x = min(max(frame.minX, visibleFrame.minX), visibleFrame.maxX - width)
        let y = min(max(frame.minY, visibleFrame.minY), visibleFrame.maxY - height)
        let clamped = NSRect(x: x, y: y, width: width, height: height)

        if clamped != frame {
            window.setFrame(clamped, display: false)
        }
    }
}
