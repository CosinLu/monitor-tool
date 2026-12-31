import AppKit

final class MainWindowController: NSObject, NSWindowDelegate {
    private enum FrameKey {
        static let originX = "MonitorToolMainWindowOriginX"
        static let originY = "MonitorToolMainWindowOriginY"
    }

    private let sampler: MetricsSampler
    private let settingsStore: SettingsStore
    private let processDetailsController: ProcessDetailsPanelController
    private let donationController = DonationWindowController()
    private let onOpenSettings: () -> Void
    private let onQuit: () -> Void

    private var window: NSWindow?
    private weak var canvasView: DashboardCanvasView?
    private var snapshotObserverID: UUID?
    private var settingsObserverID: UUID?

    init(
        sampler: MetricsSampler,
        settingsStore: SettingsStore,
        processDetailsController: ProcessDetailsPanelController,
        onOpenSettings: @escaping () -> Void,
        onQuit: @escaping () -> Void
    ) {
        self.sampler = sampler
        self.settingsStore = settingsStore
        self.processDetailsController = processDetailsController
        self.onOpenSettings = onOpenSettings
        self.onQuit = onQuit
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
        canvasView?.update()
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

    func windowDidMove(_ notification: Notification) {
        saveWindowOrigin()
    }

    func windowWillClose(_ notification: Notification) {
        saveWindowOrigin()
        sampler.setDashboardVisible(false)
        teardownObservers()
        window?.contentView = nil
        window = nil
        canvasView = nil
        DispatchQueue.main.async {
            Formatters.releaseUnusedMemory()
        }
    }

    func windowDidMiniaturize(_ notification: Notification) {
        sampler.setDashboardVisible(false)
    }

    func windowDidDeminiaturize(_ notification: Notification) {
        sampler.setDashboardVisible(true)
        canvasView?.update()
    }

    private func makeWindowIfNeeded() -> NSWindow {
        if let window {
            return window
        }

        let contentSize = NSSize(width: 340, height: 562)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: contentSize),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "MonitorTool"
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.delegate = self

        let view = DashboardCanvasView(
            frame: NSRect(origin: .zero, size: contentSize),
            sampler: sampler,
            settings: settingsStore,
            onOpenSettings: { [weak self] in
                self?.onOpenSettings()
            },
            onShowProcessDetails: { [weak self] sortMode in
                guard let self else { return }
                self.processDetailsController.show(
                    sortMode: sortMode,
                    near: self.window?.frame
                )
            },
            onShowDonation: { [weak self] in
                self?.donationController.show(near: self?.window?.frame)
            },
            onQuit: { [weak self] in
                self?.onQuit()
            }
        )
        window.contentView = view
        self.canvasView = view

        restoreWindowOrigin(window)
        self.window = window
        setupObservers()
        return window
    }

    private func setupObservers() {
        teardownObservers()
        snapshotObserverID = sampler.addSnapshotObserver { [weak self] in
            self?.canvasView?.update()
        }
        settingsObserverID = settingsStore.addObserver { [weak self] in
            self?.canvasView?.update()
        }
    }

    private func teardownObservers() {
        if let id = snapshotObserverID {
            sampler.removeSnapshotObserver(id)
            snapshotObserverID = nil
        }
        if let id = settingsObserverID {
            settingsStore.removeObserver(id)
            settingsObserverID = nil
        }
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
