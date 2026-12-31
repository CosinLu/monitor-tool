import Cocoa

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var settingsStore: SettingsStore!
    private var sampler: MetricsSampler!
    private var processDetailsController: ProcessDetailsPanelController!
    private var mainWindowController: MainWindowController!
    private var settingsWindowController: SettingsWindowController!
    private var statusBarController: StatusBarController!
    private var settingsObserverID: UUID?
    private var activeObserver: NSObjectProtocol?
    private var currentShowInDock = true

    func applicationDidFinishLaunching(_ notification: Notification) {
        settingsStore = SettingsStore()
        currentShowInDock = settingsStore.showInDock
        sampler = MetricsSampler(settings: settingsStore)
        processDetailsController = ProcessDetailsPanelController(sampler: sampler)
        settingsWindowController = SettingsWindowController(settingsStore: settingsStore)
        mainWindowController = MainWindowController(
            sampler: sampler,
            settingsStore: settingsStore,
            processDetailsController: processDetailsController,
            onOpenSettings: { [weak self] in
                self?.openSettings()
            },
            onQuit: {
                NSApp.terminate(nil)
            }
        )

        setupMainMenu()
        applyDockVisibility(settingsStore.showInDock, activateIfNeeded: false)

        statusBarController = StatusBarController(
            settingsStore: settingsStore,
            sampler: sampler,
            isMainWindowVisible: { [weak self] in
                self?.mainWindowController.isVisible ?? false
            },
            onToggleMainWindow: { [weak self] in
                self?.mainWindowController.toggle()
            },
            onShowMainWindow: { [weak self] in
                self?.mainWindowController.show()
            },
            onHideMainWindow: { [weak self] in
                self?.mainWindowController.hide()
            },
            onOpenSettings: { [weak self] in
                self?.openSettings()
            },
            onQuit: {
                NSApp.terminate(nil)
            }
        )

        setupBindings()
        mainWindowController.show()

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            Formatters.releaseUnusedMemory()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        mainWindowController?.show()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let id = settingsObserverID {
            settingsStore?.removeObserver(id)
            settingsObserverID = nil
        }
        if let activeObserver {
            NotificationCenter.default.removeObserver(activeObserver)
            self.activeObserver = nil
        }
        statusBarController?.teardown()
    }

    @objc private func openSettings() {
        settingsWindowController?.show()
    }

    @objc private func showMainWindow() {
        mainWindowController?.show()
    }

    private func setupBindings() {
        settingsObserverID = settingsStore.addObserver { [weak self] in
            guard let self else { return }
            let desired = self.settingsStore.showInDock
            if desired != self.currentShowInDock {
                self.currentShowInDock = desired
                self.applyDockVisibility(desired, activateIfNeeded: true)
            }
        }

        activeObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.settingsStore.refreshLaunchAtLoginStatus()
        }
    }

    private func applyDockVisibility(_ showInDock: Bool, activateIfNeeded: Bool) {
        let targetPolicy: NSApplication.ActivationPolicy = showInDock ? .regular : .accessory
        guard NSApp.activationPolicy() != targetPolicy else { return }

        let previouslyKeyWindow = NSApp.keyWindow
        NSApp.setActivationPolicy(targetPolicy)

        if activateIfNeeded {
            DispatchQueue.main.async {
                NSApp.activate(ignoringOtherApps: true)
                previouslyKeyWindow?.makeKeyAndOrderFront(nil)
            }
        }
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        // App menu
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: "MonitorTool")

        appMenu.addItem(
            withTitle: "关于 MonitorTool",
            action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
            keyEquivalent: ""
        )
        appMenu.addItem(.separator())

        let settingsItem = NSMenuItem(
            title: "设置…",
            action: #selector(openSettings),
            keyEquivalent: ","
        )
        settingsItem.keyEquivalentModifierMask = [.command]
        settingsItem.target = self
        appMenu.addItem(settingsItem)

        appMenu.addItem(.separator())
        appMenu.addItem(
            withTitle: "隐藏 MonitorTool",
            action: #selector(NSApplication.hide(_:)),
            keyEquivalent: "h"
        )

        let hideOthersItem = NSMenuItem(
            title: "隐藏其他",
            action: #selector(NSApplication.hideOtherApplications(_:)),
            keyEquivalent: "h"
        )
        hideOthersItem.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(hideOthersItem)

        appMenu.addItem(
            withTitle: "全部显示",
            action: #selector(NSApplication.unhideAllApplications(_:)),
            keyEquivalent: ""
        )

        appMenu.addItem(.separator())
        appMenu.addItem(
            withTitle: "退出 MonitorTool",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )

        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // Window menu
        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "窗口")

        let showMainItem = NSMenuItem(
            title: "显示主窗口",
            action: #selector(showMainWindow),
            keyEquivalent: "1"
        )
        showMainItem.keyEquivalentModifierMask = [.command]
        showMainItem.target = self
        windowMenu.addItem(showMainItem)

        windowMenu.addItem(
            withTitle: "关闭窗口",
            action: #selector(NSWindow.performClose(_:)),
            keyEquivalent: "w"
        )
        windowMenu.addItem(
            withTitle: "最小化",
            action: #selector(NSWindow.performMiniaturize(_:)),
            keyEquivalent: "m"
        )
        windowMenu.addItem(.separator())
        windowMenu.addItem(
            withTitle: "前置全部窗口",
            action: #selector(NSApplication.arrangeInFront(_:)),
            keyEquivalent: ""
        )

        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = windowMenu
    }
}
