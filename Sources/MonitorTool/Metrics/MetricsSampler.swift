import Cocoa
import Foundation

final class MetricsSampler {
    private(set) var latestSnapshot: SystemSnapshot?
    private(set) var cpuHistory: [Double] = []
    private(set) var isAuthorizingTemperature = false
    private(set) var processDetails: [ProcessStatus] = []
    private(set) var isLoadingProcessDetails = false
    private(set) var processDetailMode: ProcessSortMode?

    private let settings: SettingsStore
    private let cpuMonitor = CPUMonitor()
    private let memoryMonitor = MemoryMonitor()
    private let batteryMonitor = BatteryMonitor()
    private let thermalMonitor = ThermalMonitor()
    private let appResourceMonitor = AppResourceMonitor()
    private let processMonitor = ProcessMonitor()

    private var timer: Timer?
    private var isDashboardVisible = false
    private var isAsleep = false
    private var currentRefreshRate: RefreshRate
    private var settingsObserverID: UUID?
    private var workspaceObservers: [NSObjectProtocol] = []

    private var snapshotObservers: [UUID: () -> Void] = [:]
    private var processObservers: [UUID: () -> Void] = [:]
    private var isFetchingFallbackThermal = false
    private let historyCapacity = 60

    init(settings: SettingsStore) {
        self.settings = settings
        self.currentRefreshRate = settings.refreshRate
        setupNotifications()
        setupSettingsSubscription()
        updateTimer()
        sample()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.sample()
        }
    }

    deinit {
        timer?.invalidate()
        if let id = settingsObserverID {
            settings.removeObserver(id)
        }
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        for observer in workspaceObservers {
            workspaceCenter.removeObserver(observer)
        }
    }

    @discardableResult
    func addSnapshotObserver(_ handler: @escaping () -> Void) -> UUID {
        let id = UUID()
        snapshotObservers[id] = handler
        return id
    }

    func removeSnapshotObserver(_ id: UUID) {
        snapshotObservers.removeValue(forKey: id)
    }

    @discardableResult
    func addProcessObserver(_ handler: @escaping () -> Void) -> UUID {
        let id = UUID()
        processObservers[id] = handler
        return id
    }

    func removeProcessObserver(_ id: UUID) {
        processObservers.removeValue(forKey: id)
    }

    func setDashboardVisible(_ visible: Bool) {
        guard isDashboardVisible != visible else { return }
        isDashboardVisible = visible
        updateTimer()
        if visible {
            sample()
        }
    }

    func refreshTemperatureWithAuthorization() {
        guard !isAuthorizingTemperature else { return }
        isAuthorizingTemperature = true
        notifySnapshotObservers()

        let thermalMonitor = self.thermalMonitor
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let thermal = autoreleasepool {
                thermalMonitor.sampleWithAuthorization()
            }

            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if let snapshot = self.latestSnapshot {
                    self.latestSnapshot = SystemSnapshot(
                        cpu: snapshot.cpu,
                        memory: snapshot.memory,
                        battery: snapshot.battery,
                        thermal: thermal,
                        appResource: snapshot.appResource,
                        sampledAt: Date()
                    )
                }
                self.isAuthorizingTemperature = false
                self.notifySnapshotObservers()
            }
        }
    }

    func loadProcessDetails(sortMode: ProcessSortMode) {
        guard !isLoadingProcessDetails else { return }
        isLoadingProcessDetails = true
        processDetailMode = sortMode
        notifyProcessObservers()

        let processMonitor = self.processMonitor
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let details = autoreleasepool {
                processMonitor.sample(sortMode: sortMode)
            }

            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.processDetails = details
                self.isLoadingProcessDetails = false
                self.notifyProcessObservers()
            }
        }
    }

    func clearProcessDetails() {
        processDetails = []
        processDetailMode = nil
        isLoadingProcessDetails = false
        notifyProcessObservers()
    }

    private func setupNotifications() {
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        let sleepToken = workspaceCenter.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handleSystemWillSleep()
        }
        let wakeToken = workspaceCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handleSystemDidWake()
        }
        workspaceObservers = [sleepToken, wakeToken]
    }

    private func setupSettingsSubscription() {
        settingsObserverID = settings.addObserver { [weak self] in
            guard let self else { return }
            if self.currentRefreshRate != self.settings.refreshRate {
                self.currentRefreshRate = self.settings.refreshRate
                self.updateTimer()
            }
        }
    }

    private func handleSystemWillSleep() {
        isAsleep = true
        updateTimer()
    }

    private func handleSystemDidWake() {
        isAsleep = false
        updateTimer()
        sample()
    }

    private func updateTimer() {
        timer?.invalidate()
        timer = nil

        guard !isAsleep else { return }

        let interval = isDashboardVisible
            ? settings.refreshRate.windowOpenInterval
            : settings.refreshRate.windowClosedInterval

        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            self?.sample()
        }
        timer?.tolerance = min(interval * 0.15, 0.5)
    }

    private func sample() {
        var needsFallback = false
        let snapshot: SystemSnapshot = autoreleasepool {
            let cpu = cpuMonitor.sample()
            let memory = memoryMonitor.sample()
            let battery = batteryMonitor.sample()
            let thermalResult = thermalMonitor.sampleFast()
            needsFallback = thermalResult.needsPowermetricsFallback
            let appResource = appResourceMonitor.sample()

            return SystemSnapshot(
                cpu: cpu,
                memory: memory,
                battery: battery,
                thermal: thermalResult.status,
                appResource: appResource,
                sampledAt: Date()
            )
        }

        latestSnapshot = snapshot
        cpuHistory.append(snapshot.cpu.usagePercent)
        if cpuHistory.count > historyCapacity {
            cpuHistory.removeFirst(cpuHistory.count - historyCapacity)
        }
        notifySnapshotObservers()

        if needsFallback && !isFetchingFallbackThermal {
            isFetchingFallbackThermal = true
            let thermalMonitor = self.thermalMonitor
            DispatchQueue.global(qos: .utility).async { [weak self] in
                let thermal = autoreleasepool {
                    thermalMonitor.samplePowermetricsFallback()
                }
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.isFetchingFallbackThermal = false
                    if let current = self.latestSnapshot, thermal.averageTemperatureCelsius != nil {
                        self.latestSnapshot = SystemSnapshot(
                            cpu: current.cpu,
                            memory: current.memory,
                            battery: current.battery,
                            thermal: thermal,
                            appResource: current.appResource,
                            sampledAt: Date()
                        )
                        self.notifySnapshotObservers()
                    }
                }
            }
        }
    }

    private func notifySnapshotObservers() {
        for handler in snapshotObservers.values {
            handler()
        }
    }

    private func notifyProcessObservers() {
        for handler in processObservers.values {
            handler()
        }
    }
}
