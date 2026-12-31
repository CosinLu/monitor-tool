import Foundation
import ServiceManagement

enum RefreshRate: String, CaseIterable {
    case powerSaving
    case standard
    case realtime

    var localizedDescription: String {
        switch self {
        case .powerSaving: return "省电"
        case .standard: return "标准"
        case .realtime: return "实时"
        }
    }

    var windowClosedInterval: TimeInterval {
        switch self {
        case .powerSaving: return 15
        case .standard: return 8
        case .realtime: return 5
        }
    }

    var windowOpenInterval: TimeInterval {
        switch self {
        case .powerSaving: return 2
        case .standard: return 1
        case .realtime: return 0.5
        }
    }
}

final class SettingsStore {
    private enum Keys {
        static let refreshRate = "refreshRate"
        static let showInDock = "showInDock"
        static let showInMenuBar = "showInMenuBar"
        static let showCPUInMenuBar = "showCPUInMenuBar"
        static let showMemoryInMenuBar = "showMemoryInMenuBar"
        static let showTemperatureInMenuBar = "showTemperatureInMenuBar"
    }

    private var observers: [UUID: () -> Void] = [:]

    var refreshRate: RefreshRate {
        didSet {
            guard oldValue != refreshRate else { return }
            UserDefaults.standard.set(refreshRate.rawValue, forKey: Keys.refreshRate)
            notifyObservers()
        }
    }

    var showInDock: Bool {
        didSet {
            if !showInDock && !showInMenuBar {
                showInDock = true
                return
            }
            guard oldValue != showInDock else { return }
            UserDefaults.standard.set(showInDock, forKey: Keys.showInDock)
            notifyObservers()
        }
    }

    var showInMenuBar: Bool {
        didSet {
            if !showInMenuBar && !showInDock {
                showInMenuBar = true
                return
            }
            guard oldValue != showInMenuBar else { return }
            UserDefaults.standard.set(showInMenuBar, forKey: Keys.showInMenuBar)
            notifyObservers()
        }
    }

    var showCPUInMenuBar: Bool {
        didSet {
            guard oldValue != showCPUInMenuBar else { return }
            UserDefaults.standard.set(showCPUInMenuBar, forKey: Keys.showCPUInMenuBar)
            notifyObservers()
        }
    }

    var showMemoryInMenuBar: Bool {
        didSet {
            guard oldValue != showMemoryInMenuBar else { return }
            UserDefaults.standard.set(showMemoryInMenuBar, forKey: Keys.showMemoryInMenuBar)
            notifyObservers()
        }
    }

    var showTemperatureInMenuBar: Bool {
        didSet {
            guard oldValue != showTemperatureInMenuBar else { return }
            UserDefaults.standard.set(showTemperatureInMenuBar, forKey: Keys.showTemperatureInMenuBar)
            notifyObservers()
        }
    }

    private(set) var launchAtLogin: Bool = false
    private(set) var launchAtLoginStatus: SMAppService.Status = .notRegistered
    private(set) var launchAtLoginError: String?

    var canDisableDock: Bool { showInMenuBar }
    var canDisableMenuBar: Bool { showInDock }
    var hasMenuBarMetrics: Bool { showCPUInMenuBar || showMemoryInMenuBar || showTemperatureInMenuBar }

    var launchAtLoginRequiresApproval: Bool {
        launchAtLoginStatus == .requiresApproval
    }

    var launchAtLoginHint: String? {
        if let launchAtLoginError {
            return launchAtLoginError
        }
        switch launchAtLoginStatus {
        case .enabled:
            return "已启用，系统登录后将自动运行"
        case .requiresApproval:
            return "请在“系统设置 → 通用 → 登录项”中允许 MonitorTool 开机启动"
        case .notFound:
            return "请从 /Applications/MonitorTool.app 运行以启用开机自启"
        case .notRegistered:
            return nil
        @unknown default:
            return nil
        }
    }

    init() {
        let defaults = UserDefaults.standard

        let savedRate = defaults.string(forKey: Keys.refreshRate) ?? ""
        self.refreshRate = RefreshRate(rawValue: savedRate) ?? .standard

        let savedDock = defaults.object(forKey: Keys.showInDock) as? Bool ?? true
        let savedMenuBar = defaults.object(forKey: Keys.showInMenuBar) as? Bool ?? true
        if !savedDock && !savedMenuBar {
            self.showInDock = true
            self.showInMenuBar = true
        } else {
            self.showInDock = savedDock
            self.showInMenuBar = savedMenuBar
        }

        self.showCPUInMenuBar = defaults.bool(forKey: Keys.showCPUInMenuBar)
        self.showMemoryInMenuBar = defaults.bool(forKey: Keys.showMemoryInMenuBar)
        self.showTemperatureInMenuBar = defaults.bool(forKey: Keys.showTemperatureInMenuBar)

        refreshLaunchAtLoginStatus(notify: false)
    }

    @discardableResult
    func addObserver(_ handler: @escaping () -> Void) -> UUID {
        let id = UUID()
        observers[id] = handler
        return id
    }

    func removeObserver(_ id: UUID) {
        observers.removeValue(forKey: id)
    }

    func refreshLaunchAtLoginStatus(notify: Bool = true) {
        let status = SMAppService.mainApp.status
        let enabled = (status == .enabled || status == .requiresApproval)
        let changed = (launchAtLoginStatus != status || launchAtLogin != enabled)
        launchAtLoginStatus = status
        launchAtLogin = enabled
        if notify && changed {
            notifyObservers()
        }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        launchAtLoginError = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            launchAtLoginError = "更新开机自启失败：\(error.localizedDescription)"
        }
        refreshLaunchAtLoginStatus(notify: false)
        notifyObservers()
    }

    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    private func notifyObservers() {
        for handler in observers.values {
            handler()
        }
    }
}
