import Cocoa
import Combine

@MainActor
final class StatusBarController: NSObject {
    private var statusItem: NSStatusItem?
    private let settingsStore: SettingsStore
    private let sampler: MetricsSampler
    private let isMainWindowVisible: () -> Bool
    private let onToggleMainWindow: () -> Void
    private let onShowMainWindow: () -> Void
    private let onHideMainWindow: () -> Void
    private let onOpenSettings: () -> Void
    private let onQuit: () -> Void
    private var cancellables = Set<AnyCancellable>()

    init(
        settingsStore: SettingsStore,
        sampler: MetricsSampler,
        isMainWindowVisible: @escaping () -> Bool,
        onToggleMainWindow: @escaping () -> Void,
        onShowMainWindow: @escaping () -> Void,
        onHideMainWindow: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void,
        onQuit: @escaping () -> Void
    ) {
        self.settingsStore = settingsStore
        self.sampler = sampler
        self.isMainWindowVisible = isMainWindowVisible
        self.onToggleMainWindow = onToggleMainWindow
        self.onShowMainWindow = onShowMainWindow
        self.onHideMainWindow = onHideMainWindow
        self.onOpenSettings = onOpenSettings
        self.onQuit = onQuit
        super.init()

        updateVisibility(settingsStore.showInMenuBar)
        setupBindings()
    }

    func teardown() {
        if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
    }

    private func setupBindings() {
        settingsStore.$showInMenuBar
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] visible in
                self?.updateVisibility(visible)
            }
            .store(in: &cancellables)

        Publishers.CombineLatest3(
            settingsStore.$showCPUInMenuBar,
            settingsStore.$showMemoryInMenuBar,
            settingsStore.$showTemperatureInMenuBar
        )
        .dropFirst()
        .receive(on: DispatchQueue.main)
        .sink { [weak self] _, _, _ in
            self?.updateDisplay()
        }
        .store(in: &cancellables)

        sampler.$latestSnapshot
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.updateDisplay()
            }
            .store(in: &cancellables)
    }

    private func updateVisibility(_ visible: Bool) {
        if visible {
            if statusItem == nil {
                let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
                configureStatusItem(item)
                statusItem = item
            }
            updateDisplay()
        } else {
            teardown()
        }
    }

    private func configureStatusItem(_ item: NSStatusItem) {
        guard let button = item.button else { return }

        let image = NSImage(
            systemSymbolName: "waveform.path.ecg",
            accessibilityDescription: "System Monitor"
        )
        image?.isTemplate = true
        button.image = image
        button.imagePosition = .imageOnly
        button.action = #selector(handleStatusItemClick)
        button.target = self
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    private func updateDisplay() {
        guard let item = statusItem, let button = item.button else { return }

        let snapshot = sampler.latestSnapshot
        var segments: [String] = []

        if settingsStore.showCPUInMenuBar {
            if let cpu = snapshot?.cpu {
                segments.append(String(format: "CPU %.0f%%", cpu.usagePercent))
            } else {
                segments.append("CPU --%")
            }
        }

        if settingsStore.showMemoryInMenuBar {
            if let memory = snapshot?.memory {
                segments.append(String(format: "内存 %.0f%%", memory.usedPercent * 100))
            } else {
                segments.append("内存 --%")
            }
        }

        if settingsStore.showTemperatureInMenuBar {
            if let temp = snapshot?.thermal.averageTemperatureCelsius {
                segments.append(String(format: "%.0f°C", temp))
            } else {
                segments.append("--°C")
            }
        }

        if segments.isEmpty {
            item.length = NSStatusItem.squareLength
            button.attributedTitle = NSAttributedString(string: "")
            button.imagePosition = .imageOnly
        } else {
            item.length = NSStatusItem.variableLength
            let text = " " + segments.joined(separator: "  ")
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            ]
            button.attributedTitle = NSAttributedString(string: text, attributes: attributes)
            button.imagePosition = .imageLeading
        }
    }

    @objc private func handleStatusItemClick() {
        guard let button = statusItem?.button else { return }
        let event = NSApp.currentEvent
        let isContextClick = event?.type == .rightMouseUp
            || (event?.type == .leftMouseUp && event?.modifierFlags.contains(.control) == true)

        if isContextClick {
            showContextMenu(from: button)
        } else {
            onToggleMainWindow()
        }
    }

    private func showContextMenu(from button: NSStatusBarButton) {
        let menu = NSMenu()

        if isMainWindowVisible() {
            let hideItem = NSMenuItem(
                title: "隐藏主窗口",
                action: #selector(handleHideMainWindow),
                keyEquivalent: ""
            )
            hideItem.target = self
            menu.addItem(hideItem)
        } else {
            let showItem = NSMenuItem(
                title: "打开主窗口",
                action: #selector(handleShowMainWindow),
                keyEquivalent: ""
            )
            showItem.target = self
            menu.addItem(showItem)
        }

        let settingsItem = NSMenuItem(
            title: "设置…",
            action: #selector(handleOpenSettings),
            keyEquivalent: ","
        )
        settingsItem.keyEquivalentModifierMask = [.command]
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "退出 MonitorTool",
            action: #selector(handleQuit),
            keyEquivalent: "q"
        )
        quitItem.keyEquivalentModifierMask = [.command]
        quitItem.target = self
        menu.addItem(quitItem)

        menu.popUp(
            positioning: nil,
            at: NSPoint(x: 0, y: button.bounds.height + 4),
            in: button
        )
    }

    @objc private func handleShowMainWindow() {
        onShowMainWindow()
    }

    @objc private func handleHideMainWindow() {
        onHideMainWindow()
    }

    @objc private func handleOpenSettings() {
        onOpenSettings()
    }

    @objc private func handleQuit() {
        onQuit()
    }
}
