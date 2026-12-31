import Foundation
import Combine
import Cocoa

@MainActor
final class MetricsSampler: ObservableObject {
    @Published private(set) var latestSnapshot: SystemSnapshot?
    @Published private(set) var cpuHistory: [Double] = []
    @Published private(set) var isAuthorizingTemperature = false
    @Published private(set) var processDetails: [ProcessStatus] = []
    @Published private(set) var isLoadingProcessDetails = false
    @Published private(set) var processDetailMode: ProcessSortMode?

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
    private var cancellables = Set<AnyCancellable>()

    private let sampleQueue = DispatchQueue(label: "com.example.MonitorTool.sample", qos: .utility)
    private let processQueue = DispatchQueue(label: "com.example.MonitorTool.process-details", qos: .userInitiated)
    private let historyCapacity = 60

    init(settings: SettingsStore) {
        self.settings = settings
        setupNotifications()
        setupSettingsSubscriptions()
        updateTimer()
        sample()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.sample()
        }
    }

    deinit {
        timer?.invalidate()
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

        let thermalMonitor = self.thermalMonitor
        sampleQueue.async { [weak self] in
            let thermal = thermalMonitor.sampleWithAuthorization()

            Task { @MainActor [weak self] in
                guard let self = self else { return }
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
            }
        }
    }

    func loadProcessDetails(sortMode: ProcessSortMode) {
        guard !isLoadingProcessDetails else { return }
        isLoadingProcessDetails = true
        processDetailMode = sortMode

        let processMonitor = self.processMonitor
        processQueue.async { [weak self] in
            let details = processMonitor.sample(sortMode: sortMode)

            Task { @MainActor [weak self] in
                self?.processDetails = details
                self?.isLoadingProcessDetails = false
            }
        }
    }

    func clearProcessDetails() {
        processDetails = []
        processDetailMode = nil
        isLoadingProcessDetails = false
    }

    private func setupNotifications() {
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        workspaceCenter.publisher(for: NSWorkspace.willSleepNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.handleSystemWillSleep()
            }
            .store(in: &cancellables)

        workspaceCenter.publisher(for: NSWorkspace.didWakeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.handleSystemDidWake()
            }
            .store(in: &cancellables)
    }

    private func setupSettingsSubscriptions() {
        settings.$refreshRate
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.updateTimer()
            }
            .store(in: &cancellables)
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

        let interval: TimeInterval
        if isDashboardVisible {
            interval = settings.refreshRate.windowOpenInterval
        } else {
            interval = settings.refreshRate.windowClosedInterval
        }

        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.sample()
            }
        }
    }

    private func sample() {
        let cpuMonitor = self.cpuMonitor
        let memoryMonitor = self.memoryMonitor
        let batteryMonitor = self.batteryMonitor
        let thermalMonitor = self.thermalMonitor
        let appResourceMonitor = self.appResourceMonitor
        let capacity = historyCapacity

        sampleQueue.async { [weak self] in
            let cpu = cpuMonitor.sample()
            let memory = memoryMonitor.sample()
            let battery = batteryMonitor.sample()
            let thermal = thermalMonitor.sample()
            let appResource = appResourceMonitor.sample()

            let snapshot = SystemSnapshot(
                cpu: cpu,
                memory: memory,
                battery: battery,
                thermal: thermal,
                appResource: appResource,
                sampledAt: Date()
            )

            Task { @MainActor [weak self] in
                guard let self = self else { return }
                self.latestSnapshot = snapshot
                self.cpuHistory.append(cpu.usagePercent)
                if self.cpuHistory.count > capacity {
                    self.cpuHistory.removeFirst(self.cpuHistory.count - capacity)
                }
            }
        }
    }
}
