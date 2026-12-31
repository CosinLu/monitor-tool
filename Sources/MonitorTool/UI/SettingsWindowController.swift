import AppKit

final class SettingsWindowController: NSObject, NSWindowDelegate {
    private enum FrameKey {
        static let originX = "MonitorToolSettingsWindowOriginX"
        static let originY = "MonitorToolSettingsWindowOriginY"
    }

    private let settingsStore: SettingsStore
    private var window: NSWindow?
    private weak var canvasView: SettingsCanvasView?
    private var settingsObserverID: UUID?

    init(settingsStore: SettingsStore) {
        self.settingsStore = settingsStore
        super.init()
    }

    func show() {
        settingsStore.refreshLaunchAtLoginStatus(notify: false)

        let window = makeWindowIfNeeded()
        clampWindowToVisibleScreen(window)
        if window.isMiniaturized {
            window.deminiaturize(nil)
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        canvasView?.update()
    }

    func windowDidMove(_ notification: Notification) {
        saveWindowOrigin()
    }

    func windowWillClose(_ notification: Notification) {
        saveWindowOrigin()
        if let id = settingsObserverID {
            settingsStore.removeObserver(id)
            settingsObserverID = nil
        }
        window?.contentView = nil
        window = nil
        canvasView = nil
        DispatchQueue.main.async {
            Formatters.releaseUnusedMemory()
        }
    }

    private func makeWindowIfNeeded() -> NSWindow {
        if let window {
            return window
        }

        let contentSize = NSSize(width: 416, height: 424)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: contentSize),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "设置"
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.delegate = self

        let view = SettingsCanvasView(frame: NSRect(origin: .zero, size: contentSize), settings: settingsStore)
        window.contentView = view
        self.canvasView = view

        restoreWindowOrigin(window)
        self.window = window

        settingsObserverID = settingsStore.addObserver { [weak self] in
            self?.canvasView?.update()
        }
        return window
    }

    private func saveWindowOrigin() {
        guard let origin = window?.frame.origin else { return }
        let defaults = UserDefaults.standard
        defaults.set(Double(origin.x), forKey: FrameKey.originX)
        defaults.set(Double(origin.y), forKey: FrameKey.originY)
    }

    private func restoreWindowOrigin(_ window: NSWindow) {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: FrameKey.originX) != nil,
           defaults.object(forKey: FrameKey.originY) != nil {
            let x = CGFloat(defaults.double(forKey: FrameKey.originX))
            let y = CGFloat(defaults.double(forKey: FrameKey.originY))
            window.setFrameOrigin(NSPoint(x: x, y: y))
        } else {
            window.center()
        }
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
