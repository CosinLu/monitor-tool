import AppKit

final class DonationWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?

    func show(near parentFrame: NSRect?) {
        let window = makeWindowIfNeeded()
        position(window, near: parentFrame)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        window?.contentView = nil
        window = nil
        DispatchQueue.main.async {
            Formatters.releaseUnusedMemory()
        }
    }

    private func makeWindowIfNeeded() -> NSWindow {
        if let window {
            return window
        }

        let contentSize = NSSize(width: 280, height: 400)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: contentSize),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "打赏作者"
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.delegate = self

        let container = DonationCanvasView(frame: NSRect(origin: .zero, size: contentSize), image: loadDonationImage())
        window.contentView = container

        self.window = window
        return window
    }

    private func position(_ window: NSWindow, near parentFrame: NSRect?) {
        let screen = (parentFrame.flatMap { frame in
            NSScreen.screens.first { $0.visibleFrame.intersects(frame) }
        } ?? NSScreen.main ?? NSScreen.screens.first)
        guard let visibleFrame = screen?.visibleFrame else {
            window.center()
            return
        }

        let size = window.frame.size
        let proposed: NSPoint
        if let parentFrame {
            proposed = NSPoint(
                x: parentFrame.midX - size.width / 2,
                y: parentFrame.midY - size.height / 2
            )
        } else {
            proposed = NSPoint(
                x: visibleFrame.midX - size.width / 2,
                y: visibleFrame.midY - size.height / 2
            )
        }

        let x = min(max(proposed.x, visibleFrame.minX + 8), visibleFrame.maxX - size.width - 8)
        let y = min(max(proposed.y, visibleFrame.minY + 8), visibleFrame.maxY - size.height - 8)
        window.setFrameOrigin(NSPoint(x: x, y: y))
    }

    private func loadDonationImage() -> NSImage? {
        if let url = Bundle.main.url(forResource: "donation-wechat", withExtension: "png"),
           let image = NSImage(contentsOf: url) {
            return image
        }

        let candidateBundleURLs = [
            Bundle.main.resourceURL?.appendingPathComponent("MonitorTool_MonitorTool.bundle"),
            Bundle.main.bundleURL.appendingPathComponent("MonitorTool_MonitorTool.bundle")
        ].compactMap { $0 }

        for bundleURL in candidateBundleURLs {
            if let bundle = Bundle(url: bundleURL),
               let url = bundle.url(forResource: "donation-wechat", withExtension: "png"),
               let image = NSImage(contentsOf: url) {
                return image
            }
        }

        guard let url = Bundle.module.url(forResource: "donation-wechat", withExtension: "png") else {
            return nil
        }
        return NSImage(contentsOf: url)
    }
}

private final class DonationCanvasView: NSView {
    private var cgImage: CGImage?

    override var isFlipped: Bool { true }

    init(frame: NSRect, image: NSImage?) {
        self.cgImage = image?.cgImage(forProposedRect: nil, context: nil, hints: nil)
        super.init(frame: frame)
        wantsLayer = true
        buildLayers()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        buildLayers()
    }

    private func buildLayers() {
        guard let root = layer else { return }
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        CATransaction.begin()
        CATransaction.setDisableActions(true)

        root.sublayers?.forEach { $0.removeFromSuperlayer() }
        root.backgroundColor = NSColor.windowBackgroundColor.cgColor

        root.addSublayer(LayerUI.makeText(
            frame: NSRect(x: 18, y: 14, width: bounds.width - 36, height: 22),
            text: "打赏作者",
            size: 15,
            weight: .semibold,
            scale: scale
        ))
        root.addSublayer(LayerUI.makeText(
            frame: NSRect(x: 18, y: 38, width: bounds.width - 36, height: 18),
            text: "如果此工具对你有所帮助，感谢支持与肯定。",
            size: 11.5,
            color: .secondaryLabelColor,
            scale: scale
        ))

        let imageRect = NSRect(x: 25, y: 74, width: 230, height: 310)
        if let cgImage {
            let imgLayer = LayerUI.makeBox(frame: imageRect, cornerRadius: 8)
            imgLayer.contents = cgImage
            imgLayer.contentsGravity = .resizeAspectFill
            imgLayer.borderWidth = 1
            imgLayer.borderColor = NSColor.separatorColor.withAlphaComponent(0.25).cgColor
            root.addSublayer(imgLayer)
        } else {
            root.addSublayer(LayerUI.makeText(
                frame: NSRect(x: 25, y: imageRect.midY - 8, width: 230, height: 18),
                text: "收款码加载失败",
                size: 12,
                color: .secondaryLabelColor,
                alignment: .center,
                scale: scale
            ))
        }

        CATransaction.commit()
    }
}
