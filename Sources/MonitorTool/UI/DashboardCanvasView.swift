import AppKit
import QuartzCore

// MARK: - Shared Pure CALayer / CATextLayer Helpers (Zero draw(_:), Zero Sub-NSViews)

enum LayerUI {
    static func makeBox(frame: NSRect, cornerRadius: CGFloat = 0) -> CALayer {
        let layer = CALayer()
        layer.frame = frame
        layer.cornerRadius = cornerRadius
        layer.masksToBounds = cornerRadius > 0
        return layer
    }

    static func makeText(
        frame: NSRect,
        text: String = "",
        size: CGFloat,
        weight: NSFont.Weight = .regular,
        color: NSColor = .labelColor,
        alignment: CATextLayerAlignmentMode = .left,
        monospaced: Bool = false,
        truncation: CATextLayerTruncationMode = .end,
        scale: CGFloat
    ) -> CATextLayer {
        let layer = CATextLayer()
        layer.frame = frame
        let normalizedWeight: NSFont.Weight = (weight == .regular) ? .regular : .semibold
        let font = monospaced
            ? NSFont.monospacedDigitSystemFont(ofSize: size, weight: normalizedWeight)
            : NSFont.systemFont(ofSize: size, weight: normalizedWeight)
        layer.font = font
        layer.fontSize = size
        layer.foregroundColor = color.cgColor
        layer.alignmentMode = alignment
        layer.truncationMode = truncation
        layer.isWrapped = false
        layer.contentsScale = scale
        layer.string = text
        return layer
    }

    static func setBoxColors(_ layer: CALayer, fill: NSColor, border: NSColor? = nil) {
        layer.backgroundColor = fill.cgColor
        if let border {
            layer.borderWidth = 0.8
            layer.borderColor = border.cgColor
        } else {
            layer.borderWidth = 0
            layer.borderColor = nil
        }
    }

    static func setText(_ layer: CATextLayer, _ value: String) {
        if (layer.string as? String) != value {
            layer.string = value
        }
    }

    static func updateScaleRecursively(_ layer: CALayer, scale: CGFloat) {
        if let textLayer = layer as? CATextLayer {
            textLayer.contentsScale = scale
        }
        if let sublayers = layer.sublayers {
            for sub in sublayers {
                updateScaleRecursively(sub, scale: scale)
            }
        }
    }
}

final class DashboardCanvasView: NSView {
    private enum ActionID: Equatable {
        case donation
        case cpuDetails
        case memoryDetails
        case authorizeTemperature
        case openSettings
        case quit
    }

    private struct PillControl {
        let id: ActionID
        let box: CALayer
        let label: CATextLayer
        let bordered: Bool
        var tint: NSColor
        var enabled: Bool
    }

    private let sampler: MetricsSampler
    private let settings: SettingsStore
    private let onOpenSettings: () -> Void
    private let onShowProcessDetails: (ProcessSortMode) -> Void
    private let onShowDonation: () -> Void
    private let onQuit: () -> Void

    private var scale: CGFloat {
        window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
    }

    private var pills: [PillControl] = []
    private var hoveredAction: ActionID?
    private var trackingArea: NSTrackingArea?

    // Banner
    private var bannerCard: CALayer!
    private var bannerDot: CALayer!
    private var bannerLabel: CATextLayer!

    // CPU
    private var cpuCard: CALayer!
    private var cpuDot: CALayer!
    private var cpuUsageLabel: CATextLayer!
    private var cpuSubLabel: CATextLayer!
    private var trendBgLayer: CALayer!
    private var trendFillLayer: CAShapeLayer!
    private var trendLineLayer: CAShapeLayer!

    // Memory
    private var memCard: CALayer!
    private var memDot: CALayer!
    private var memUsedLabel: CATextLayer!
    private var memPressureLabel: CATextLayer!
    private var memBarTrack: CALayer!
    private var memBarFill: CALayer!
    private var memTotalLabel: CATextLayer!
    private var memAvailLabel: CATextLayer!

    // App Resource
    private var appCard: CALayer!
    private var appDot: CALayer!
    private var appCPUValue: CATextLayer!
    private var appMemValue: CATextLayer!

    // Battery & Thermal
    private var btCard: CALayer!
    private var btDot: CALayer!
    private var batPercentTitle: CATextLayer!
    private var batPercentValue: CATextLayer!
    private var batStateTitle: CATextLayer!
    private var batStateValue: CATextLayer!
    private var batPowerTitle: CATextLayer!
    private var batPowerValue: CATextLayer!
    private var batRateValue: CATextLayer!
    private var btDivider: CALayer!
    private var thermalValue: CATextLayer!
    private var tempAvgValue: CATextLayer!
    private var tempMaxValue: CATextLayer!
    private var tempMinValue: CATextLayer!
    private var tempSrcValue: CATextLayer!

    // Static labels that need appearance color updates
    private var primaryLabels: [CATextLayer] = []
    private var secondaryLabels: [CATextLayer] = []

    // Bottom bar
    private var bottomDivider: CALayer!
    private var updatedAtLabel: CATextLayer!

    override var isFlipped: Bool { true }

    init(
        frame: NSRect,
        sampler: MetricsSampler,
        settings: SettingsStore,
        onOpenSettings: @escaping () -> Void,
        onShowProcessDetails: @escaping (ProcessSortMode) -> Void,
        onShowDonation: @escaping () -> Void,
        onQuit: @escaping () -> Void
    ) {
        self.sampler = sampler
        self.settings = settings
        self.onOpenSettings = onOpenSettings
        self.onShowProcessDetails = onShowProcessDetails
        self.onShowDonation = onShowDonation
        self.onQuit = onQuit
        super.init(frame: frame)

        wantsLayer = true
        buildLayers()
        applyThemeColors()
        update()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyThemeColors()
        update()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        if let root = layer {
            LayerUI.updateScaleRecursively(root, scale: scale)
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let match = pills.first { $0.enabled && $0.box.frame.contains(point) }?.id
        if match != hoveredAction {
            hoveredAction = match
            if match != nil {
                NSCursor.pointingHand.set()
            } else {
                NSCursor.arrow.set()
            }
            refreshPills()
        }
    }

    override func mouseExited(with event: NSEvent) {
        if hoveredAction != nil {
            hoveredAction = nil
            NSCursor.arrow.set()
            refreshPills()
        }
    }

    override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard let pill = pills.first(where: { $0.enabled && $0.box.frame.contains(point) }) else {
            return
        }
        switch pill.id {
        case .donation:
            onShowDonation()
        case .cpuDetails:
            onShowProcessDetails(.cpu)
        case .memoryDetails:
            onShowProcessDetails(.memory)
        case .authorizeTemperature:
            sampler.refreshTemperatureWithAuthorization()
        case .openSettings:
            onOpenSettings()
        case .quit:
            onQuit()
        }
    }

    func update() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)

        let snapshot = sampler.latestSnapshot

        // Banner
        let oColor = overallColor
        LayerUI.setBoxColors(bannerCard, fill: oColor.withAlphaComponent(0.13), border: oColor.withAlphaComponent(0.24))
        bannerDot.backgroundColor = oColor.cgColor
        LayerUI.setText(bannerLabel, overallText)

        // CPU
        let cpu = snapshot?.cpu
        LayerUI.setText(cpuUsageLabel, cpu.map { String(format: "%.1f%%", $0.usagePercent) } ?? "--")
        let uStr = cpu.map { String(format: "%.1f%%", $0.userPercent) } ?? "--"
        let sStr = cpu.map { String(format: "%.1f%%", $0.systemPercent) } ?? "--"
        LayerUI.setText(cpuSubLabel, "用户 \(uStr) · 系统 \(sStr)")
        updateTrendLine(values: sampler.cpuHistory, color: cpuTrendColor)

        // Memory
        let mem = snapshot?.memory
        LayerUI.setText(memUsedLabel, mem.map { Formatters.memoryString($0.usedBytes) } ?? "--")
        LayerUI.setText(memTotalLabel, "总量 " + (mem.map { Formatters.memoryString($0.totalBytes) } ?? "--"))
        LayerUI.setText(memAvailLabel, "可用 " + (mem.map { Formatters.memoryString($0.availableBytes) } ?? "--"))
        LayerUI.setText(memPressureLabel, "压力：" + (mem?.pressure.localizedDescription ?? "--"))
        let pColor = memoryPressureColor
        memPressureLabel.foregroundColor = pColor.cgColor
        memBarFill.backgroundColor = pColor.cgColor
        let ratio = min(max(mem?.usedPercent ?? 0, 0), 1)
        let barW = memBarTrack.bounds.width
        memBarFill.frame = NSRect(x: 0, y: 0, width: ratio > 0 ? max(6, barW * CGFloat(ratio)) : 0, height: 6)

        // App Resource
        let appRes = snapshot?.appResource
        LayerUI.setText(appCPUValue, appRes.map { String(format: "%.2f%%", $0.cpuUsagePercent) } ?? "--")
        appCPUValue.foregroundColor = appCPUColor.cgColor
        LayerUI.setText(appMemValue, appRes.map { Formatters.memoryString($0.memoryBytes) } ?? "--")
        appMemValue.foregroundColor = appMemoryColor.cgColor

        // Battery
        if let battery = snapshot?.battery {
            LayerUI.setText(batPercentTitle, "电量")
            batPercentValue.isHidden = false
            batStateTitle.isHidden = false
            batStateValue.isHidden = false
            batPowerTitle.isHidden = false
            batPowerValue.isHidden = false

            LayerUI.setText(batPercentValue, "\(battery.percentage)%")
            batPercentValue.foregroundColor = batteryColor(battery).cgColor

            let statusText: String
            if let minutes = battery.timeRemainingMinutes, minutes > 0 {
                let h = minutes / 60
                let m = minutes % 60
                let remain = h > 0 ? "剩余 \(h)小时\(m)分" : "剩余 \(m)分钟"
                statusText = "\(batteryStatusText(battery)) · \(remain)"
            } else {
                statusText = batteryStatusText(battery)
            }
            LayerUI.setText(batStateValue, statusText)
            batStateValue.foregroundColor = batteryStatusColor(battery).cgColor

            LayerUI.setText(batPowerValue, battery.isLowPowerModeEnabled ? "低电量模式" : "标准模式")
            batPowerValue.foregroundColor = (battery.isLowPowerModeEnabled ? NSColor.systemYellow : NSColor.systemGreen).cgColor
        } else {
            LayerUI.setText(batPercentTitle, "未检测到电池")
            batPercentValue.isHidden = true
            batStateTitle.isHidden = true
            batStateValue.isHidden = true
            batPowerTitle.isHidden = true
            batPowerValue.isHidden = true
        }

        LayerUI.setText(batRateValue, settings.refreshRate.localizedDescription)
        batRateValue.foregroundColor = refreshRateColor.cgColor

        // Thermal
        LayerUI.setText(thermalValue, snapshot?.thermal.state.localizedDescription ?? "--")
        thermalValue.foregroundColor = thermalColor.cgColor
        updatePill(
            id: .authorizeTemperature,
            title: sampler.isAuthorizingTemperature ? "读取中" : "授权刷新",
            tint: sampler.isAuthorizingTemperature ? .secondaryLabelColor : .systemBlue,
            enabled: !sampler.isAuthorizingTemperature
        )

        let thermal = snapshot?.thermal
        updateTempLayer(tempAvgValue, prefix: "平均 ", celsius: thermal?.averageTemperatureCelsius)
        updateTempLayer(tempMaxValue, prefix: "最高 ", celsius: thermal?.maximumTemperatureCelsius)
        updateTempLayer(tempMinValue, prefix: "最低 ", celsius: thermal?.minimumTemperatureCelsius)

        LayerUI.setText(tempSrcValue, "温度来源：\(temperatureSourceText)")
        tempSrcValue.foregroundColor = temperatureStatusColor.cgColor

        if let date = snapshot?.sampledAt {
            LayerUI.setText(updatedAtLabel, "更新于 \(Formatters.clockTimeString(date))")
        }

        CATransaction.commit()
    }

    // MARK: - Build Layer Tree

    private func buildLayers() {
        guard let root = layer else { return }
        let s = scale
        let pad: CGFloat = 12
        let w = bounds.width - pad * 2
        var y: CGFloat = 10

        // 1. Banner
        bannerCard = LayerUI.makeBox(frame: NSRect(x: pad, y: y, width: w, height: 36), cornerRadius: 8)
        root.addSublayer(bannerCard)
        bannerDot = LayerUI.makeBox(frame: NSRect(x: pad + 12, y: y + 13.5, width: 9, height: 9), cornerRadius: 4.5)
        root.addSublayer(bannerDot)
        bannerLabel = LayerUI.makeText(frame: NSRect(x: pad + 28, y: y + 9, width: w - 114, height: 18), size: 13, weight: .medium, scale: s)
        primaryLabels.append(bannerLabel)
        root.addSublayer(bannerLabel)
        addPill(id: .donation, frame: NSRect(x: pad + w - 82, y: y + 7, width: 74, height: 22), title: "♥ 打赏作者", tint: .systemPink, bordered: true)
        y += 44

        // 2. CPU
        cpuCard = LayerUI.makeBox(frame: NSRect(x: pad, y: y, width: w, height: 96), cornerRadius: 8)
        root.addSublayer(cpuCard)
        cpuDot = LayerUI.makeBox(frame: NSRect(x: pad + 10, y: y + 11.5, width: 7, height: 7), cornerRadius: 3.5)
        root.addSublayer(cpuDot)
        let cpuTitle = LayerUI.makeText(frame: NSRect(x: pad + 22, y: y + 7, width: 100, height: 17), text: "CPU", size: 12.5, weight: .semibold, scale: s)
        primaryLabels.append(cpuTitle)
        root.addSublayer(cpuTitle)
        addPill(id: .cpuDetails, frame: NSRect(x: pad + w - 70, y: y + 7, width: 60, height: 20), title: "查看详情", tint: .systemBlue, bordered: true)

        cpuUsageLabel = LayerUI.makeText(frame: NSRect(x: pad + 10, y: y + 27, width: 110, height: 27), text: "--", size: 22, weight: .bold, monospaced: true, scale: s)
        primaryLabels.append(cpuUsageLabel)
        root.addSublayer(cpuUsageLabel)

        cpuSubLabel = LayerUI.makeText(frame: NSRect(x: pad + 115, y: y + 36, width: w - 125, height: 16), text: "用户 -- · 系统 --", size: 11, color: .secondaryLabelColor, alignment: .right, monospaced: true, scale: s)
        secondaryLabels.append(cpuSubLabel)
        root.addSublayer(cpuSubLabel)

        trendBgLayer = LayerUI.makeBox(frame: NSRect(x: pad + 10, y: y + 58, width: w - 20, height: 29), cornerRadius: 4)
        trendFillLayer = CAShapeLayer()
        trendFillLayer.frame = trendBgLayer.bounds
        trendFillLayer.lineWidth = 0
        trendFillLayer.isGeometryFlipped = true
        trendLineLayer = CAShapeLayer()
        trendLineLayer.frame = trendBgLayer.bounds
        trendLineLayer.fillColor = nil
        trendLineLayer.lineWidth = 1.5
        trendLineLayer.lineJoin = .round
        trendLineLayer.isGeometryFlipped = true
        trendBgLayer.addSublayer(trendFillLayer)
        trendBgLayer.addSublayer(trendLineLayer)
        root.addSublayer(trendBgLayer)
        y += 104

        // 3. Memory
        memCard = LayerUI.makeBox(frame: NSRect(x: pad, y: y, width: w, height: 86), cornerRadius: 8)
        root.addSublayer(memCard)
        memDot = LayerUI.makeBox(frame: NSRect(x: pad + 10, y: y + 11.5, width: 7, height: 7), cornerRadius: 3.5)
        root.addSublayer(memDot)
        let memTitle = LayerUI.makeText(frame: NSRect(x: pad + 22, y: y + 7, width: 100, height: 17), text: "内存", size: 12.5, weight: .semibold, scale: s)
        primaryLabels.append(memTitle)
        root.addSublayer(memTitle)
        addPill(id: .memoryDetails, frame: NSRect(x: pad + w - 70, y: y + 7, width: 60, height: 20), title: "查看详情", tint: .systemBlue, bordered: true)

        memUsedLabel = LayerUI.makeText(frame: NSRect(x: pad + 10, y: y + 28, width: 140, height: 20), text: "--", size: 16, weight: .semibold, monospaced: true, scale: s)
        primaryLabels.append(memUsedLabel)
        root.addSublayer(memUsedLabel)

        memPressureLabel = LayerUI.makeText(frame: NSRect(x: pad + 150, y: y + 31, width: w - 160, height: 16), text: "压力：--", size: 11, weight: .medium, alignment: .right, scale: s)
        root.addSublayer(memPressureLabel)

        memBarTrack = LayerUI.makeBox(frame: NSRect(x: pad + 10, y: y + 53, width: w - 20, height: 6), cornerRadius: 3)
        memBarFill = LayerUI.makeBox(frame: NSRect(x: 0, y: 0, width: 0, height: 6), cornerRadius: 3)
        memBarTrack.addSublayer(memBarFill)
        root.addSublayer(memBarTrack)

        memTotalLabel = LayerUI.makeText(frame: NSRect(x: pad + 10, y: y + 64, width: 150, height: 16), text: "总量 --", size: 11, color: .secondaryLabelColor, monospaced: true, scale: s)
        secondaryLabels.append(memTotalLabel)
        root.addSublayer(memTotalLabel)

        memAvailLabel = LayerUI.makeText(frame: NSRect(x: pad + 150, y: y + 64, width: w - 160, height: 16), text: "可用 --", size: 11, color: .secondaryLabelColor, alignment: .right, monospaced: true, scale: s)
        secondaryLabels.append(memAvailLabel)
        root.addSublayer(memAvailLabel)
        y += 94

        // 4. App Resource
        appCard = LayerUI.makeBox(frame: NSRect(x: pad, y: y, width: w, height: 68), cornerRadius: 8)
        root.addSublayer(appCard)
        appDot = LayerUI.makeBox(frame: NSRect(x: pad + 10, y: y + 11.5, width: 7, height: 7), cornerRadius: 3.5)
        root.addSublayer(appDot)
        let appTitle = LayerUI.makeText(frame: NSRect(x: pad + 22, y: y + 7, width: 140, height: 17), text: "本 App 占用", size: 12.5, weight: .semibold, scale: s)
        primaryLabels.append(appTitle)
        root.addSublayer(appTitle)

        let appCPUTitle = LayerUI.makeText(frame: NSRect(x: pad + 10, y: y + 27, width: 80, height: 16), text: "CPU", size: 12, color: .secondaryLabelColor, scale: s)
        secondaryLabels.append(appCPUTitle)
        root.addSublayer(appCPUTitle)

        appCPUValue = LayerUI.makeText(frame: NSRect(x: pad + 100, y: y + 26, width: w - 110, height: 18), text: "--", size: 14, weight: .semibold, alignment: .right, monospaced: true, scale: s)
        root.addSublayer(appCPUValue)

        let appMemTitle = LayerUI.makeText(frame: NSRect(x: pad + 10, y: y + 46, width: 80, height: 16), text: "内存", size: 12, color: .secondaryLabelColor, scale: s)
        secondaryLabels.append(appMemTitle)
        root.addSublayer(appMemTitle)

        appMemValue = LayerUI.makeText(frame: NSRect(x: pad + 100, y: y + 45, width: w - 110, height: 18), text: "--", size: 14, weight: .semibold, alignment: .right, monospaced: true, scale: s)
        root.addSublayer(appMemValue)
        y += 76

        // 5. Battery & Thermal
        btCard = LayerUI.makeBox(frame: NSRect(x: pad, y: y, width: w, height: 196), cornerRadius: 8)
        root.addSublayer(btCard)
        btDot = LayerUI.makeBox(frame: NSRect(x: pad + 10, y: y + 11.5, width: 7, height: 7), cornerRadius: 3.5)
        root.addSublayer(btDot)
        let btTitle = LayerUI.makeText(frame: NSRect(x: pad + 22, y: y + 7, width: 140, height: 17), text: "电池与温度", size: 12.5, weight: .semibold, scale: s)
        primaryLabels.append(btTitle)
        root.addSublayer(btTitle)

        batPercentTitle = LayerUI.makeText(frame: NSRect(x: pad + 10, y: y + 27, width: 110, height: 16), text: "电量", size: 11, color: .secondaryLabelColor, scale: s)
        secondaryLabels.append(batPercentTitle)
        root.addSublayer(batPercentTitle)

        batPercentValue = LayerUI.makeText(frame: NSRect(x: pad + 120, y: y + 25, width: w - 130, height: 19), text: "--", size: 15, weight: .semibold, alignment: .right, monospaced: true, scale: s)
        root.addSublayer(batPercentValue)

        batStateTitle = LayerUI.makeText(frame: NSRect(x: pad + 10, y: y + 46, width: 70, height: 16), text: "充电状态", size: 11, color: .secondaryLabelColor, scale: s)
        secondaryLabels.append(batStateTitle)
        root.addSublayer(batStateTitle)

        batStateValue = LayerUI.makeText(frame: NSRect(x: pad + 80, y: y + 46, width: w - 90, height: 16), text: "--", size: 11, weight: .medium, alignment: .right, scale: s)
        root.addSublayer(batStateValue)

        batPowerTitle = LayerUI.makeText(frame: NSRect(x: pad + 10, y: y + 64, width: 70, height: 16), text: "电源模式", size: 11, color: .secondaryLabelColor, scale: s)
        secondaryLabels.append(batPowerTitle)
        root.addSublayer(batPowerTitle)

        batPowerValue = LayerUI.makeText(frame: NSRect(x: pad + 80, y: y + 64, width: w - 90, height: 16), text: "--", size: 11, weight: .medium, alignment: .right, scale: s)
        root.addSublayer(batPowerValue)

        let batRateTitle = LayerUI.makeText(frame: NSRect(x: pad + 10, y: y + 82, width: 70, height: 16), text: "采样模式", size: 11, color: .secondaryLabelColor, scale: s)
        secondaryLabels.append(batRateTitle)
        root.addSublayer(batRateTitle)

        batRateValue = LayerUI.makeText(frame: NSRect(x: pad + 80, y: y + 82, width: w - 90, height: 16), text: "--", size: 11, weight: .medium, alignment: .right, scale: s)
        root.addSublayer(batRateValue)

        btDivider = LayerUI.makeBox(frame: NSRect(x: pad + 10, y: y + 103, width: w - 20, height: 1))
        root.addSublayer(btDivider)

        let thermalTitle = LayerUI.makeText(frame: NSRect(x: pad + 10, y: y + 112, width: 60, height: 17), text: "热状态", size: 12, scale: s)
        primaryLabels.append(thermalTitle)
        root.addSublayer(thermalTitle)

        thermalValue = LayerUI.makeText(frame: NSRect(x: pad + 70, y: y + 112, width: w - 148, height: 17), text: "--", size: 12, weight: .medium, alignment: .right, scale: s)
        root.addSublayer(thermalValue)

        addPill(id: .authorizeTemperature, frame: NSRect(x: pad + w - 70, y: y + 110, width: 60, height: 20), title: "授权刷新", tint: .systemBlue, bordered: true)

        let colW = (w - 20) / 3
        tempAvgValue = LayerUI.makeText(frame: NSRect(x: pad + 10, y: y + 142, width: colW, height: 19), text: "平均 --°C", size: 12.5, weight: .semibold, alignment: .left, monospaced: true, scale: s)
        tempMaxValue = LayerUI.makeText(frame: NSRect(x: pad + 10 + colW, y: y + 142, width: colW, height: 19), text: "最高 --°C", size: 12.5, weight: .semibold, alignment: .center, monospaced: true, scale: s)
        tempMinValue = LayerUI.makeText(frame: NSRect(x: pad + 10 + colW * 2, y: y + 142, width: colW, height: 19), text: "最低 --°C", size: 12.5, weight: .semibold, alignment: .right, monospaced: true, scale: s)
        root.addSublayer(tempAvgValue)
        root.addSublayer(tempMaxValue)
        root.addSublayer(tempMinValue)

        tempSrcValue = LayerUI.makeText(frame: NSRect(x: pad + 10, y: y + 170, width: w - 20, height: 16), text: "温度来源：--", size: 11, color: .secondaryLabelColor, alignment: .left, scale: s)
        root.addSublayer(tempSrcValue)

        // 6. Bottom bar
        let bottomY = bounds.height - 36
        bottomDivider = LayerUI.makeBox(frame: NSRect(x: 0, y: bottomY, width: bounds.width, height: 1))
        root.addSublayer(bottomDivider)

        addPill(id: .openSettings, frame: NSRect(x: 10, y: bottomY + 7, width: 74, height: 22), title: "设置 (⌘,)", tint: .secondaryLabelColor, bordered: false)

        updatedAtLabel = LayerUI.makeText(frame: NSRect(x: 90, y: bottomY + 11, width: bounds.width - 150, height: 15), size: 10.5, color: .secondaryLabelColor, alignment: .center, monospaced: true, scale: s)
        secondaryLabels.append(updatedAtLabel)
        root.addSublayer(updatedAtLabel)

        addPill(id: .quit, frame: NSRect(x: bounds.width - 52, y: bottomY + 7, width: 42, height: 22), title: "退出", tint: .systemRed, bordered: false)
    }

    private func addPill(id: ActionID, frame: NSRect, title: String, tint: NSColor, bordered: Bool) {
        guard let root = layer else { return }
        let box = LayerUI.makeBox(frame: frame, cornerRadius: bordered ? frame.height / 2 : 5)
        let fontSize: CGFloat = bordered ? 10 : 11.5
        let label = LayerUI.makeText(
            frame: NSRect(x: 2, y: (frame.height - 14) / 2, width: frame.width - 4, height: 15),
            text: title,
            size: fontSize,
            weight: .medium,
            color: tint,
            alignment: .center,
            scale: scale
        )
        box.addSublayer(label)
        root.addSublayer(box)
        pills.append(PillControl(id: id, box: box, label: label, bordered: bordered, tint: tint, enabled: true))
    }

    private func updatePill(id: ActionID, title: String, tint: NSColor, enabled: Bool) {
        guard let index = pills.firstIndex(where: { $0.id == id }) else { return }
        pills[index].tint = tint
        pills[index].enabled = enabled
        LayerUI.setText(pills[index].label, title)
        applyPillStyle(pills[index])
    }

    private func refreshPills() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for pill in pills {
            applyPillStyle(pill)
        }
        CATransaction.commit()
    }

    private func applyPillStyle(_ pill: PillControl) {
        let hovered = pill.enabled && hoveredAction == pill.id
        pill.label.foregroundColor = pill.tint.cgColor
        if pill.bordered {
            LayerUI.setBoxColors(
                pill.box,
                fill: pill.tint.withAlphaComponent(hovered ? 0.20 : 0.10),
                border: pill.tint.withAlphaComponent(hovered ? 0.45 : 0.26)
            )
        } else {
            LayerUI.setBoxColors(
                pill.box,
                fill: hovered ? pill.tint.withAlphaComponent(0.12) : .clear
            )
        }
    }

    private func applyThemeColors() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)

        layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor

        let cardFill = NSColor.secondaryLabelColor.withAlphaComponent(0.08)
        let cardBorder = NSColor.separatorColor.withAlphaComponent(0.22)
        LayerUI.setBoxColors(cpuCard, fill: cardFill, border: cardBorder)
        LayerUI.setBoxColors(memCard, fill: cardFill, border: cardBorder)
        LayerUI.setBoxColors(appCard, fill: cardFill, border: cardBorder)
        LayerUI.setBoxColors(btCard, fill: cardFill, border: cardBorder)

        cpuDot.backgroundColor = NSColor.systemBlue.cgColor
        memDot.backgroundColor = NSColor.systemPurple.cgColor
        appDot.backgroundColor = NSColor.systemTeal.cgColor
        btDot.backgroundColor = NSColor.systemGreen.cgColor

        trendBgLayer.backgroundColor = NSColor.separatorColor.withAlphaComponent(0.18).cgColor
        memBarTrack.backgroundColor = NSColor.separatorColor.withAlphaComponent(0.28).cgColor
        btDivider.backgroundColor = NSColor.separatorColor.withAlphaComponent(0.32).cgColor
        bottomDivider.backgroundColor = NSColor.separatorColor.withAlphaComponent(0.35).cgColor

        let primaryCG = NSColor.labelColor.cgColor
        let secondaryCG = NSColor.secondaryLabelColor.cgColor
        for l in primaryLabels { l.foregroundColor = primaryCG }
        for l in secondaryLabels { l.foregroundColor = secondaryCG }

        for pill in pills { applyPillStyle(pill) }

        CATransaction.commit()
    }

    private func updateTrendLine(values: [Double], color: NSColor) {
        trendLineLayer.strokeColor = color.cgColor
        trendFillLayer.fillColor = color.withAlphaComponent(0.15).cgColor

        let rect = trendBgLayer.bounds
        guard values.count >= 2, rect.width > 4, rect.height > 4 else {
            trendLineLayer.path = nil
            trendFillLayer.path = nil
            return
        }

        let maxValue = max(values.max() ?? 1.0, 10.0)
        let inner = rect.insetBy(dx: 2, dy: 3)
        let stepX = inner.width / CGFloat(values.count - 1)

        let linePath = CGMutablePath()
        let fillPath = CGMutablePath()

        for (index, value) in values.enumerated() {
            let x = inner.minX + CGFloat(index) * stepX
            let normalized = CGFloat(min(max(value / maxValue, 0), 1))
            let y = inner.maxY - normalized * inner.height
            let point = CGPoint(x: x, y: y)
            if index == 0 {
                linePath.move(to: point)
                fillPath.move(to: CGPoint(x: x, y: inner.maxY))
                fillPath.addLine(to: point)
            } else {
                linePath.addLine(to: point)
                fillPath.addLine(to: point)
            }
        }

        fillPath.addLine(to: CGPoint(x: inner.maxX, y: inner.maxY))
        fillPath.closeSubpath()

        trendLineLayer.path = linePath
        trendFillLayer.path = fillPath
    }

    private func updateTempLayer(_ layer: CATextLayer, prefix: String, celsius: Double?) {
        let value = celsius.map { String(format: "%.0f°C", $0) } ?? "--°C"
        LayerUI.setText(layer, prefix + value)
        layer.foregroundColor = temperatureColor(celsius).cgColor
    }

    // MARK: - Status & Colors

    private var overallText: String {
        guard let snapshot = sampler.latestSnapshot else { return "正在采集…" }
        if snapshot.thermal.state == .critical || snapshot.thermal.state == .serious {
            return "系统温度偏高"
        }
        if snapshot.memory.pressure == .high {
            return "内存压力较高"
        }
        if snapshot.cpu.usagePercent > 80 {
            return "CPU 负载较高"
        }
        return "系统状态正常"
    }

    private var overallColor: NSColor {
        guard let snapshot = sampler.latestSnapshot else { return .secondaryLabelColor }
        if snapshot.thermal.state == .critical || snapshot.thermal.state == .serious {
            return .systemRed
        }
        if snapshot.memory.pressure == .high || snapshot.cpu.usagePercent > 80 {
            return .systemYellow
        }
        return .systemGreen
    }

    private var cpuTrendColor: NSColor {
        guard let cpu = sampler.latestSnapshot?.cpu else { return .systemBlue }
        if cpu.usagePercent > 80 { return .systemRed }
        if cpu.usagePercent > 50 { return .systemYellow }
        return .systemBlue
    }

    private var memoryPressureColor: NSColor {
        switch sampler.latestSnapshot?.memory.pressure {
        case .high: return .systemRed
        case .elevated: return .systemYellow
        default: return .systemGreen
        }
    }

    private var appCPUColor: NSColor {
        guard let cpu = sampler.latestSnapshot?.appResource.cpuUsagePercent else { return .secondaryLabelColor }
        if cpu >= 2 { return .systemRed }
        if cpu >= 1 { return .systemYellow }
        return .systemGreen
    }

    private var appMemoryColor: NSColor {
        guard let bytes = sampler.latestSnapshot?.appResource.memoryBytes else { return .secondaryLabelColor }
        let mb = Double(bytes) / 1_048_576
        if mb >= 20 { return .systemRed }
        if mb >= 18 { return .systemYellow }
        return .systemGreen
    }

    private func batteryColor(_ battery: BatteryStatus) -> NSColor {
        if battery.isLowPowerModeEnabled { return .systemYellow }
        if battery.isCharging { return .systemGreen }
        if battery.percentage <= 20 { return .systemRed }
        if battery.percentage <= 50 { return .systemYellow }
        return .systemGreen
    }

    private func batteryStatusText(_ battery: BatteryStatus) -> String {
        if battery.isCharging { return "充电中" }
        if battery.isPluggedIn { return "已连接电源" }
        return "使用电池"
    }

    private func batteryStatusColor(_ battery: BatteryStatus) -> NSColor {
        if battery.isCharging { return .systemGreen }
        if battery.isPluggedIn { return .systemBlue }
        return .secondaryLabelColor
    }

    private var refreshRateColor: NSColor {
        switch settings.refreshRate {
        case .powerSaving: return .systemYellow
        case .standard: return .systemGreen
        case .realtime: return .systemBlue
        }
    }

    private var thermalColor: NSColor {
        switch sampler.latestSnapshot?.thermal.state {
        case .critical: return .systemRed
        case .serious: return .systemOrange
        case .fair: return .systemYellow
        default: return .systemGreen
        }
    }

    private func temperatureColor(_ celsius: Double?) -> NSColor {
        guard let celsius else { return .secondaryLabelColor }
        if celsius >= 90 { return .systemRed }
        if celsius >= 75 { return .systemOrange }
        if celsius >= 60 { return .systemYellow }
        return .systemGreen
    }

    private var temperatureStatusColor: NSColor {
        switch sampler.latestSnapshot?.thermal.temperatureStatus {
        case .available: return .secondaryLabelColor
        case .needsPermission, .unavailable: return .systemYellow
        default: return .secondaryLabelColor
        }
    }

    private var temperatureSourceText: String {
        guard let thermal = sampler.latestSnapshot?.thermal else { return "--" }
        switch thermal.temperatureStatus {
        case .available:
            let source = thermal.temperatureSource ?? "HID 传感器"
            if thermal.temperatureSensorCount > 0 {
                return "\(source) · \(thermal.temperatureSensorCount) 个"
            }
            return source
        case .needsPermission:
            return "需要权限或不可用，已降级"
        case .unavailable:
            return "不可用，已降级为热状态"
        }
    }
}
