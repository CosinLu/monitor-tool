import AppKit
import QuartzCore

final class ProcessDetailsPanelController: NSObject, NSWindowDelegate {
    private let sampler: MetricsSampler
    private var window: NSWindow?
    private weak var canvasView: ProcessDetailsCanvasView?
    private var processObserverID: UUID?

    init(sampler: MetricsSampler) {
        self.sampler = sampler
        super.init()
    }

    func show(sortMode: ProcessSortMode, near parentFrame: NSRect? = nil) {
        sampler.loadProcessDetails(sortMode: sortMode)

        let window = makeWindowIfNeeded()
        window.title = title(for: sortMode)
        if !window.isVisible {
            position(window, near: parentFrame)
        }
        if window.isMiniaturized {
            window.deminiaturize(nil)
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        canvasView?.update()
    }

    func close() {
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        if let id = processObserverID {
            sampler.removeProcessObserver(id)
            processObserverID = nil
        }
        sampler.clearProcessDetails()
        window?.contentView = nil
        window = nil
        canvasView = nil
        DispatchQueue.main.async {
            Formatters.releaseUnusedMemory()
        }
    }

    private func title(for sortMode: ProcessSortMode) -> String {
        switch sortMode {
        case .cpu: return "CPU 占用详情"
        case .memory: return "内存占用详情"
        }
    }

    private func makeWindowIfNeeded() -> NSWindow {
        if let window {
            return window
        }

        let contentSize = NSSize(width: 356, height: 404)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: contentSize),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.delegate = self

        let view = ProcessDetailsCanvasView(
            frame: NSRect(origin: .zero, size: contentSize),
            sampler: sampler
        )
        window.contentView = view
        self.canvasView = view
        self.window = window

        processObserverID = sampler.addProcessObserver { [weak self] in
            self?.canvasView?.update()
        }
        return window
    }

    private func position(_ window: NSWindow, near parentFrame: NSRect?) {
        let screenFrame = (parentFrame.flatMap { frame in
            NSScreen.screens.first { $0.visibleFrame.intersects(frame) }
        } ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame
        let visibleFrame = screenFrame ?? .zero
        let windowSize = window.frame.size

        let proposedOrigin: NSPoint
        if let parentFrame {
            let rightX = parentFrame.maxX + 12
            let leftX = parentFrame.minX - windowSize.width - 12
            let x = (rightX + windowSize.width <= visibleFrame.maxX - 8) ? rightX : leftX
            proposedOrigin = NSPoint(
                x: x,
                y: parentFrame.maxY - windowSize.height
            )
        } else {
            proposedOrigin = NSPoint(
                x: visibleFrame.midX - windowSize.width / 2,
                y: visibleFrame.midY - windowSize.height / 2
            )
        }

        let x = min(max(proposedOrigin.x, visibleFrame.minX + 8), visibleFrame.maxX - windowSize.width - 8)
        let y = min(max(proposedOrigin.y, visibleFrame.minY + 8), visibleFrame.maxY - windowSize.height - 8)
        window.setFrameOrigin(NSPoint(x: x, y: y))
    }
}

private final class ProcessDetailsCanvasView: NSView {
    private let sampler: MetricsSampler
    private var refreshButtonRect: NSRect = .zero
    private var isHoveringRefresh = false
    private var trackingArea: NSTrackingArea?

    private var scale: CGFloat {
        window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
    }

    override var isFlipped: Bool { true }

    init(frame: NSRect, sampler: MetricsSampler) {
        self.sampler = sampler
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
        let hovering = !sampler.isLoadingProcessDetails && refreshButtonRect.contains(point)
        if hovering != isHoveringRefresh {
            isHoveringRefresh = hovering
            if hovering {
                NSCursor.pointingHand.set()
            } else {
                NSCursor.arrow.set()
            }
            rebuildLayers()
        }
    }

    override func mouseExited(with event: NSEvent) {
        if isHoveringRefresh {
            isHoveringRefresh = false
            NSCursor.arrow.set()
            rebuildLayers()
        }
    }

    override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard !sampler.isLoadingProcessDetails,
              refreshButtonRect.contains(point),
              let mode = sampler.processDetailMode else {
            return
        }
        sampler.loadProcessDetails(sortMode: mode)
    }

    func update() {
        rebuildLayers()
    }

    private func rebuildLayers() {
        guard let root = layer else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)

        root.sublayers?.forEach { $0.removeFromSuperlayer() }
        root.backgroundColor = NSColor.windowBackgroundColor.cgColor

        let s = scale
        let headerHeight: CGFloat = 36

        let headerBg = LayerUI.makeBox(frame: NSRect(x: 0, y: 0, width: bounds.width, height: headerHeight))
        headerBg.backgroundColor = NSColor.secondaryLabelColor.withAlphaComponent(0.05).cgColor
        root.addSublayer(headerBg)

        root.addSublayer(LayerUI.makeText(
            frame: NSRect(x: 14, y: 11, width: bounds.width - 90, height: 15),
            text: "按需采样，关闭窗口后不持续读取",
            size: 11,
            color: .secondaryLabelColor,
            scale: s
        ))

        refreshButtonRect = NSRect(x: bounds.width - 66, y: 8, width: 52, height: 20)
        let enabled = !sampler.isLoadingProcessDetails
        let tint: NSColor = enabled ? .systemBlue : .secondaryLabelColor
        let pill = LayerUI.makeBox(frame: refreshButtonRect, cornerRadius: 10)
        LayerUI.setBoxColors(
            pill,
            fill: tint.withAlphaComponent(isHoveringRefresh && enabled ? 0.20 : 0.10),
            border: tint.withAlphaComponent(isHoveringRefresh && enabled ? 0.45 : 0.28)
        )
        pill.addSublayer(LayerUI.makeText(
            frame: NSRect(x: 2, y: 3, width: refreshButtonRect.width - 4, height: 14),
            text: enabled ? "刷新" : "采集中",
            size: 10.5,
            weight: .medium,
            color: tint,
            alignment: .center,
            scale: s
        ))
        root.addSublayer(pill)

        let headerDiv = LayerUI.makeBox(frame: NSRect(x: 0, y: headerHeight, width: bounds.width, height: 1))
        headerDiv.backgroundColor = NSColor.separatorColor.withAlphaComponent(0.32).cgColor
        root.addSublayer(headerDiv)

        let contentTop = headerHeight + 1
        if sampler.isLoadingProcessDetails {
            addCenteredMessage("正在采集进程信息…", top: contentTop, root: root, scale: s)
            CATransaction.commit()
            return
        }

        if sampler.processDetails.isEmpty {
            addCenteredMessage("暂无进程数据", top: contentTop, root: root, scale: s)
            CATransaction.commit()
            return
        }

        let colHeaderY = contentTop + 8
        let memRight = bounds.width - 14
        let cpuRight = memRight - 74
        let pidRight = cpuRight - 54
        let nameWidth = max(pidRight - 54 - 14, 80)

        root.addSublayer(LayerUI.makeText(frame: NSRect(x: 14, y: colHeaderY, width: nameWidth, height: 15), text: "进程", size: 11, weight: .medium, color: .secondaryLabelColor, scale: s))
        root.addSublayer(LayerUI.makeText(frame: NSRect(x: pidRight - 52, y: colHeaderY, width: 52, height: 15), text: "PID", size: 11, weight: .medium, color: .secondaryLabelColor, alignment: .right, scale: s))
        root.addSublayer(LayerUI.makeText(frame: NSRect(x: cpuRight - 52, y: colHeaderY, width: 52, height: 15), text: "CPU", size: 11, weight: .medium, color: .secondaryLabelColor, alignment: .right, scale: s))
        root.addSublayer(LayerUI.makeText(frame: NSRect(x: memRight - 70, y: colHeaderY, width: 70, height: 15), text: "内存", size: 11, weight: .medium, color: .secondaryLabelColor, alignment: .right, scale: s))

        let listTop = contentTop + 28
        let listDiv = LayerUI.makeBox(frame: NSRect(x: 0, y: listTop, width: bounds.width, height: 1))
        listDiv.backgroundColor = NSColor.separatorColor.withAlphaComponent(0.28).cgColor
        root.addSublayer(listDiv)

        let rowHeight: CGFloat = 28
        for (index, process) in sampler.processDetails.prefix(12).enumerated() {
            let rowY = listTop + 1 + CGFloat(index) * rowHeight
            if index % 2 == 1 {
                let rowBg = LayerUI.makeBox(frame: NSRect(x: 0, y: rowY, width: bounds.width, height: rowHeight))
                rowBg.backgroundColor = NSColor.secondaryLabelColor.withAlphaComponent(0.04).cgColor
                root.addSublayer(rowBg)
            }

            let textY = rowY + 6
            root.addSublayer(LayerUI.makeText(
                frame: NSRect(x: 14, y: textY, width: nameWidth, height: 16),
                text: process.name,
                size: 12,
                weight: .medium,
                truncation: .middle,
                scale: s
            ))
            root.addSublayer(LayerUI.makeText(
                frame: NSRect(x: pidRight - 52, y: textY + 1, width: 52, height: 15),
                text: "\(process.pid)",
                size: 11,
                color: .secondaryLabelColor,
                alignment: .right,
                monospaced: true,
                scale: s
            ))
            root.addSublayer(LayerUI.makeText(
                frame: NSRect(x: cpuRight - 52, y: textY + 1, width: 52, height: 15),
                text: String(format: "%.1f%%", process.cpuPercent),
                size: 11,
                alignment: .right,
                monospaced: true,
                scale: s
            ))
            root.addSublayer(LayerUI.makeText(
                frame: NSRect(x: memRight - 70, y: textY + 1, width: 70, height: 15),
                text: Formatters.memoryString(process.memoryBytes),
                size: 11,
                alignment: .right,
                monospaced: true,
                scale: s
            ))

            let div = LayerUI.makeBox(frame: NSRect(x: 14, y: rowY + rowHeight - 1, width: bounds.width - 14, height: 1))
            div.backgroundColor = NSColor.separatorColor.withAlphaComponent(0.18).cgColor
            root.addSublayer(div)
        }

        CATransaction.commit()
    }

    private func addCenteredMessage(_ message: String, top: CGFloat, root: CALayer, scale: CGFloat) {
        let midY = top + (bounds.height - top) / 2 - 8
        root.addSublayer(LayerUI.makeText(
            frame: NSRect(x: 16, y: midY, width: bounds.width - 32, height: 18),
            text: message,
            size: 12,
            color: .secondaryLabelColor,
            alignment: .center,
            scale: scale
        ))
    }
}
