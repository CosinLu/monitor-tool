import AppKit
import QuartzCore

final class SettingsCanvasView: NSView {
    private enum ActionID: Equatable {
        case toggleLaunchAtLogin
        case openLoginItems
        case toggleDock
        case toggleMenuBar
        case toggleMenuBarCPU
        case toggleMenuBarMemory
        case toggleMenuBarTemp
        case selectRefreshRate(RefreshRate)
    }

    private struct HitTarget {
        let id: ActionID
        let rect: NSRect
        let enabled: Bool
    }

    private let settings: SettingsStore
    private var hitTargets: [HitTarget] = []
    private var hoveredAction: ActionID?
    private var trackingArea: NSTrackingArea?

    private var scale: CGFloat {
        window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
    }

    override var isFlipped: Bool { true }

    init(frame: NSRect, settings: SettingsStore) {
        self.settings = settings
        super.init(frame: frame)
        wantsLayer = true
        rebuildLayers()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        rebuildLayers()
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
        let match = hitTargets.first { $0.enabled && $0.rect.contains(point) }?.id
        if match != hoveredAction {
            hoveredAction = match
            if match != nil {
                NSCursor.pointingHand.set()
            } else {
                NSCursor.arrow.set()
            }
            rebuildLayers()
        }
    }

    override func mouseExited(with event: NSEvent) {
        if hoveredAction != nil {
            hoveredAction = nil
            NSCursor.arrow.set()
            rebuildLayers()
        }
    }

    override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard let target = hitTargets.first(where: { $0.enabled && $0.rect.contains(point) }) else {
            return
        }

        switch target.id {
        case .toggleLaunchAtLogin:
            settings.setLaunchAtLogin(!settings.launchAtLogin)
        case .openLoginItems:
            settings.openLoginItemsSettings()
        case .toggleDock:
            settings.showInDock.toggle()
        case .toggleMenuBar:
            settings.showInMenuBar.toggle()
        case .toggleMenuBarCPU:
            settings.showCPUInMenuBar.toggle()
        case .toggleMenuBarMemory:
            settings.showMemoryInMenuBar.toggle()
        case .toggleMenuBarTemp:
            settings.showTemperatureInMenuBar.toggle()
        case .selectRefreshRate(let rate):
            settings.refreshRate = rate
        }

        rebuildLayers()
    }

    func update() {
        rebuildLayers()
    }

    private func rebuildLayers() {
        guard let root = layer else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)

        root.sublayers?.forEach { $0.removeFromSuperlayer() }
        hitTargets.removeAll(keepingCapacity: true)
        root.backgroundColor = NSColor.windowBackgroundColor.cgColor

        let s = scale
        let pad: CGFloat = 16
        let width = bounds.width - pad * 2
        var y: CGFloat = 12

        // Section 1: 通用
        y = addSectionTitle("通用", x: pad + 4, y: y, root: root, scale: s)
        let hasLoginHint = settings.launchAtLoginHint != nil
        let hasDockHint = !settings.canDisableDock
        let generalHeight: CGFloat = 72 + (hasLoginHint ? 22 : 0) + (hasDockHint ? 16 : 0)
        let generalRect = NSRect(x: pad, y: y, width: width, height: generalHeight)
        addCard(generalRect, root: root)

        var rowY = generalRect.minY + 10
        addToggleRow(
            in: NSRect(x: generalRect.minX + 12, y: rowY, width: generalRect.width - 24, height: 22),
            title: "开机自动启动",
            isOn: settings.launchAtLogin,
            enabled: true,
            action: .toggleLaunchAtLogin,
            root: root,
            scale: s
        )
        rowY += 24

        if let hint = settings.launchAtLoginHint {
            let hintColor: NSColor = settings.launchAtLoginError != nil
                ? .systemRed
                : (settings.launchAtLoginRequiresApproval ? .systemOrange : .secondaryLabelColor)

            var maxHintWidth = generalRect.width - 24
            if settings.launchAtLoginRequiresApproval {
                let btnRect = NSRect(x: generalRect.maxX - 84, y: rowY - 2, width: 72, height: 20)
                addPill(in: btnRect, title: "打开登录项", tint: .systemBlue, action: .openLoginItems, root: root, scale: s)
                maxHintWidth -= 80
            }

            root.addSublayer(LayerUI.makeText(
                frame: NSRect(x: generalRect.minX + 12, y: rowY, width: maxHintWidth, height: 16),
                text: hint,
                size: 10.5,
                color: hintColor,
                scale: s
            ))
            rowY += 20
        }

        addDivider(x: generalRect.minX + 12, y: rowY + 3, width: generalRect.width - 24, root: root)
        rowY += 10

        addToggleRow(
            in: NSRect(x: generalRect.minX + 12, y: rowY, width: generalRect.width - 24, height: 22),
            title: "在 Dock 中显示",
            isOn: settings.showInDock,
            enabled: settings.canDisableDock,
            action: .toggleDock,
            root: root,
            scale: s
        )
        rowY += 22

        if hasDockHint {
            root.addSublayer(LayerUI.makeText(
                frame: NSRect(x: generalRect.minX + 12, y: rowY + 1, width: generalRect.width - 24, height: 15),
                text: "已隐藏菜单栏图标，需至少保留 Dock 或菜单栏之一显示",
                size: 10.5,
                color: .secondaryLabelColor,
                scale: s
            ))
        }

        y = generalRect.maxY + 12

        // Section 2: 菜单栏
        y = addSectionTitle("菜单栏", x: pad + 4, y: y, root: root, scale: s)
        let hasMenuHint = !settings.canDisableMenuBar
        let menuCardHeight: CGFloat = 132 + (hasMenuHint ? 16 : 0)
        let menuRect = NSRect(x: pad, y: y, width: width, height: menuCardHeight)
        addCard(menuRect, root: root)

        rowY = menuRect.minY + 10
        addToggleRow(
            in: NSRect(x: menuRect.minX + 12, y: rowY, width: menuRect.width - 24, height: 22),
            title: "在菜单栏中显示",
            isOn: settings.showInMenuBar,
            enabled: settings.canDisableMenuBar,
            action: .toggleMenuBar,
            root: root,
            scale: s
        )
        rowY += 24

        if hasMenuHint {
            root.addSublayer(LayerUI.makeText(
                frame: NSRect(x: menuRect.minX + 12, y: rowY - 1, width: menuRect.width - 24, height: 15),
                text: "已隐藏 Dock 图标，需至少保留 Dock 或菜单栏之一显示",
                size: 10.5,
                color: .secondaryLabelColor,
                scale: s
            ))
            rowY += 16
        }

        addDivider(x: menuRect.minX + 12, y: rowY + 2, width: menuRect.width - 24, root: root)
        rowY += 9

        let subEnabled = settings.showInMenuBar
        addToggleRow(
            in: NSRect(x: menuRect.minX + 12, y: rowY, width: menuRect.width - 24, height: 22),
            title: "在菜单栏显示 CPU 使用率",
            isOn: settings.showCPUInMenuBar,
            enabled: subEnabled,
            action: .toggleMenuBarCPU,
            root: root,
            scale: s
        )
        rowY += 28

        addToggleRow(
            in: NSRect(x: menuRect.minX + 12, y: rowY, width: menuRect.width - 24, height: 22),
            title: "在菜单栏显示内存占用",
            isOn: settings.showMemoryInMenuBar,
            enabled: subEnabled,
            action: .toggleMenuBarMemory,
            root: root,
            scale: s
        )
        rowY += 28

        addToggleRow(
            in: NSRect(x: menuRect.minX + 12, y: rowY, width: menuRect.width - 24, height: 22),
            title: "在菜单栏显示实时温度",
            isOn: settings.showTemperatureInMenuBar,
            enabled: subEnabled,
            action: .toggleMenuBarTemp,
            root: root,
            scale: s
        )

        y = menuRect.maxY + 12

        // Section 3: 采样
        y = addSectionTitle("采样", x: pad + 4, y: y, root: root, scale: s)
        let samplingRect = NSRect(x: pad, y: y, width: width, height: 64)
        addCard(samplingRect, root: root)

        root.addSublayer(LayerUI.makeText(
            frame: NSRect(x: samplingRect.minX + 12, y: samplingRect.minY + 13, width: 100, height: 18),
            text: "刷新频率",
            size: 12.5,
            scale: s
        ))

        let segRect = NSRect(x: samplingRect.maxX - 186, y: samplingRect.minY + 9, width: 174, height: 24)
        addRefreshRateSegment(in: segRect, root: root, scale: s)

        let intervalText = "窗口关闭后: \(Int(settings.refreshRate.windowClosedInterval)) 秒 · 窗口打开后: \(String(format: "%.1f", settings.refreshRate.windowOpenInterval)) 秒"
        root.addSublayer(LayerUI.makeText(
            frame: NSRect(x: samplingRect.minX + 12, y: samplingRect.minY + 41, width: samplingRect.width - 24, height: 16),
            text: intervalText,
            size: 10.5,
            color: .secondaryLabelColor,
            scale: s
        ))

        // Bottom shortcut bar
        let bottomY = bounds.height - 32
        addDivider(x: 0, y: bottomY, width: bounds.width, root: root)
        root.addSublayer(LayerUI.makeText(
            frame: NSRect(x: pad, y: bottomY + 9, width: bounds.width - pad * 2, height: 16),
            text: "快捷键：⌘, 打开设置 · ⌘1 主窗口 · ⌘W 关闭窗口 · ⌘Q 退出",
            size: 10.5,
            color: .secondaryLabelColor,
            scale: s
        ))

        CATransaction.commit()
    }

    private func addSectionTitle(_ title: String, x: CGFloat, y: CGFloat, root: CALayer, scale: CGFloat) -> CGFloat {
        root.addSublayer(LayerUI.makeText(
            frame: NSRect(x: x, y: y, width: 200, height: 16),
            text: title,
            size: 11.5,
            weight: .semibold,
            color: .secondaryLabelColor,
            scale: scale
        ))
        return y + 19
    }

    private func addCard(_ rect: NSRect, root: CALayer) {
        let card = LayerUI.makeBox(frame: rect, cornerRadius: 8)
        LayerUI.setBoxColors(
            card,
            fill: NSColor.secondaryLabelColor.withAlphaComponent(0.08),
            border: NSColor.separatorColor.withAlphaComponent(0.22)
        )
        root.addSublayer(card)
    }

    private func addDivider(x: CGFloat, y: CGFloat, width: CGFloat, root: CALayer) {
        let div = LayerUI.makeBox(frame: NSRect(x: x, y: y, width: width, height: 1))
        div.backgroundColor = NSColor.separatorColor.withAlphaComponent(0.28).cgColor
        root.addSublayer(div)
    }

    private func addToggleRow(
        in rect: NSRect,
        title: String,
        isOn: Bool,
        enabled: Bool,
        action: ActionID,
        root: CALayer,
        scale: CGFloat
    ) {
        hitTargets.append(HitTarget(id: action, rect: rect, enabled: enabled))

        root.addSublayer(LayerUI.makeText(
            frame: NSRect(x: rect.minX, y: rect.minY + 3, width: rect.width - 44, height: 17),
            text: title,
            size: 12.5,
            color: enabled ? .labelColor : .tertiaryLabelColor,
            scale: scale
        ))

        let switchW: CGFloat = 34
        let switchH: CGFloat = 19
        let switchRect = NSRect(x: rect.maxX - switchW, y: rect.midY - switchH / 2, width: switchW, height: switchH)
        let track = LayerUI.makeBox(frame: switchRect, cornerRadius: switchH / 2)
        let alpha: CGFloat = enabled ? 1.0 : 0.42
        let baseColor: NSColor = isOn
            ? NSColor.systemGreen.withAlphaComponent(alpha)
            : NSColor.secondaryLabelColor.withAlphaComponent(0.28 * alpha)
        track.backgroundColor = baseColor.cgColor
        if enabled && hoveredAction == action {
            track.borderWidth = 1.0
            track.borderColor = NSColor.labelColor.withAlphaComponent(0.2).cgColor
        }
        root.addSublayer(track)

        let knobSize: CGFloat = 15
        let knobX = isOn ? (switchW - knobSize - 2) : 2
        let knob = LayerUI.makeBox(frame: NSRect(x: knobX, y: 2, width: knobSize, height: knobSize), cornerRadius: knobSize / 2)
        knob.backgroundColor = NSColor.white.withAlphaComponent(enabled ? 1.0 : 0.75).cgColor
        track.addSublayer(knob)
    }

    private func addRefreshRateSegment(in rect: NSRect, root: CALayer, scale: CGFloat) {
        let outer = LayerUI.makeBox(frame: rect, cornerRadius: 6)
        outer.backgroundColor = NSColor.secondaryLabelColor.withAlphaComponent(0.12).cgColor
        root.addSublayer(outer)

        let cases = RefreshRate.allCases
        let segW = rect.width / CGFloat(cases.count)

        for (index, rate) in cases.enumerated() {
            let itemRect = NSRect(
                x: rect.minX + CGFloat(index) * segW + 2,
                y: rect.minY + 2,
                width: segW - 4,
                height: rect.height - 4
            )
            let action = ActionID.selectRefreshRate(rate)
            hitTargets.append(HitTarget(id: action, rect: itemRect, enabled: true))

            let isSelected = (settings.refreshRate == rate)
            let itemBox = LayerUI.makeBox(frame: itemRect, cornerRadius: 4.5)
            if isSelected {
                LayerUI.setBoxColors(itemBox, fill: .controlBackgroundColor, border: NSColor.separatorColor.withAlphaComponent(0.35))
            } else if hoveredAction == action {
                itemBox.backgroundColor = NSColor.labelColor.withAlphaComponent(0.06).cgColor
            }
            root.addSublayer(itemBox)

            root.addSublayer(LayerUI.makeText(
                frame: NSRect(x: itemRect.minX, y: itemRect.minY + 3, width: itemRect.width, height: 15),
                text: rate.localizedDescription,
                size: 11.5,
                weight: isSelected ? .semibold : .regular,
                color: isSelected ? .labelColor : .secondaryLabelColor,
                alignment: .center,
                scale: scale
            ))
        }
    }

    private func addPill(in rect: NSRect, title: String, tint: NSColor, action: ActionID, root: CALayer, scale: CGFloat) {
        hitTargets.append(HitTarget(id: action, rect: rect, enabled: true))
        let isHovered = hoveredAction == action
        let box = LayerUI.makeBox(frame: rect, cornerRadius: rect.height / 2)
        LayerUI.setBoxColors(
            box,
            fill: tint.withAlphaComponent(isHovered ? 0.20 : 0.10),
            border: tint.withAlphaComponent(isHovered ? 0.45 : 0.28)
        )
        box.addSublayer(LayerUI.makeText(
            frame: NSRect(x: 2, y: (rect.height - 14) / 2, width: rect.width - 4, height: 15),
            text: title,
            size: 10,
            weight: .medium,
            color: tint,
            alignment: .center,
            scale: scale
        ))
        root.addSublayer(box)
    }
}
