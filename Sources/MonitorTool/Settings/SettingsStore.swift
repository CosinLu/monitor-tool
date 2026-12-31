import Combine
import Foundation
import ServiceManagement

enum RefreshRate: String, CaseIterable, Identifiable {
    case powerSaving
    case standard
    case realtime

    var id: String { rawValue }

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

@MainActor
final class SettingsStore: ObservableObject {
    private enum Keys {
        static let refreshRate = "refreshRate"
        static let showInDock = "showInDock"
        static let showInMenuBar = "showInMenuBar"
        static let showCPUInMenuBar = "showCPUInMenuBar"
        static let showMemoryInMenuBar = "showMemoryInMenuBar"
        static let showTemperatureInMenuBar = "showTemperatureInMenuBar"
    }

    @Published var refreshRate: RefreshRate {
        didSet {
            UserDefaults.standard.set(refreshRate.rawValue, forKey: Keys.refreshRate)
        }
    }

    @Published var showInDock: Bool {
        didSet {
            if !showInDock && !showInMenuBar {
                showInDock = true
                return
            }
            UserDefaults.standard.set(showInDock, forKey: Keys.showInDock)
        }
    }

    @Published var showInMenuBar: Bool {
        didSet {
            if !showInMenuBar && !showInDock {
                showInMenuBar = true
                return
            }
            UserDefaults.standard.set(showInMenuBar, forKey: Keys.showInMenuBar)
        }
    }

    @Published var showCPUInMenuBar: Bool {
        didSet {
            UserDefaults.standard.set(showCPUInMenuBar, forKey: Keys.showCPUInMenuBar)
        }
    }

    @Published var showMemoryInMenuBar: Bool {
        didSet {
            UserDefaults.standard.set(showMemoryInMenuBar, forKey: Keys.showMemoryInMenuBar)
        }
    }

    @Published var showTemperatureInMenuBar: Bool {
        didSet {
            UserDefaults.standard.set(showTemperatureInMenuBar, forKey: Keys.showTemperatureInMenuBar)
        }
    }

    @Published private(set) var launchAtLogin: Bool = false
    @Published private(set) var launchAtLoginStatus: SMAppService.Status = .notRegistered
    @Published private(set) var launchAtLoginError: String?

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

        refreshLaunchAtLoginStatus()
    }

    func refreshLaunchAtLoginStatus() {
        let status = SMAppService.mainApp.status
        launchAtLoginStatus = status
        launchAtLogin = (status == .enabled || status == .requiresApproval)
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
        refreshLaunchAtLoginStatus()
    }

    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
