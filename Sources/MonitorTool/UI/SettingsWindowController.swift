import Cocoa
import SwiftUI

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let settingsStore: SettingsStore
    private var window: NSWindow?

    init(settingsStore: SettingsStore) {
        self.settingsStore = settingsStore
        super.init()
    }

    func show() {
        settingsStore.refreshLaunchAtLoginStatus()

        let window = makeWindowIfNeeded()
        clampWindowToVisibleScreen(window)
        if window.isMiniaturized {
            window.deminiaturize(nil)
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindowIfNeeded() -> NSWindow {
        if let window {
            return window
        }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 470),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "设置"
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.delegate = self

        let rootView = SettingsView()
            .environmentObject(settingsStore)
            .frame(width: 460, height: 470)

        window.contentViewController = NSHostingController(rootView: rootView)

        let autosaveName = NSWindow.FrameAutosaveName("MonitorToolSettingsWindow")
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

        let x = min(max(frame.minX, visibleFrame.minX), visibleFrame.maxX - frame.width)
        let y = min(max(frame.minY, visibleFrame.minY), visibleFrame.maxY - frame.height)
        let clampedOrigin = NSPoint(x: x, y: y)

        if clampedOrigin != frame.origin {
            window.setFrameOrigin(clampedOrigin)
        }
    }
}
