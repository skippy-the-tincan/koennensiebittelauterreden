import AppKit

private extension NSColor {
    static func fromHex(_ hex: String) -> NSColor {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var val: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&val)
        let r = CGFloat((val >> 16) & 0xFF) / 255.0
        let g = CGFloat((val >> 8) & 0xFF) / 255.0
        let b = CGFloat(val & 0xFF) / 255.0
        return NSColor(calibratedRed: r, green: g, blue: b, alpha: 1.0)
    }
}

final class BeamerOverlayWindow: NSPanel {
    private let barContainer = NSView()
    private let textField = NSTextField(labelWithString: "")
    private var currentScreen: NSScreen?
    private var lastVisible = false

    init(screen: NSScreen?) {
        let target = screen ?? BeamerOverlayWindow.preferredBeamerScreen()
        let frame = target?.frame ?? NSRect(x: 0, y: 0, width: 1280, height: 720)

        super.init(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        self.currentScreen = target
        // Kritisch fuer Keynote im Vollbild auf dem Beamer:
        // .screenSaver liegt ueber dem Keynote-Praesentationsfenster,
        // .canJoinAllSpaces + .fullScreenAuxiliary bleiben in allen Vollbild-Spaces sichtbar.
        self.level = .screenSaver
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        self.isOpaque = false
        self.backgroundColor = .clear
        self.hasShadow = false
        self.ignoresMouseEvents = true
        self.hidesOnDeactivate = false
        self.alphaValue = 0.0

        setupViews()
        if let s = target {
            moveToScreen(s)
        }
        self.orderFrontRegardless()
    }

    static func preferredBeamerScreen() -> NSScreen? {
        let screens = NSScreen.screens
        if screens.count > 1 {
            return screens[1]
        }
        return screens.first
    }

    private func setupViews() {
        let root = NSView(frame: self.frame)
        root.wantsLayer = true
        root.layer?.backgroundColor = NSColor.clear.cgColor
        self.contentView = root

        barContainer.wantsLayer = true
        barContainer.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.92).cgColor
        barContainer.layer?.cornerRadius = 10
        barContainer.layer?.borderWidth = 2
        barContainer.layer?.borderColor = NSColor.fromHex("#3A3A3A").cgColor
        root.addSubview(barContainer)

        textField.alignment = .center
        textField.lineBreakMode = .byWordWrapping
        textField.maximumNumberOfLines = 3
        textField.isEditable = false
        textField.isSelectable = false
        textField.drawsBackground = false
        textField.textColor = .white
        textField.font = NSFont.systemFont(ofSize: 56, weight: .semibold)
        barContainer.addSubview(textField)
    }

    func moveToScreen(_ screen: NSScreen) {
        self.currentScreen = screen
        self.setFrame(screen.frame, display: true)
        self.contentView?.frame = NSRect(origin: .zero, size: screen.frame.size)
        self.orderFrontRegardless()
    }

    func apply(snapshot: SubSnapshot) {
        let screenSize = self.currentScreen?.frame.size ?? self.frame.size
        let horizontalMargin: CGFloat = max(36, screenSize.width * 0.04)
        let barWidth = screenSize.width - horizontalMargin * 2
        let fontPt = CGFloat(snapshot.fontPt)
        let lineCount = max(1, min(3, snapshot.lines.count))
        let verticalPadding: CGFloat = 24
        let lineHeight = fontPt * 1.28
        let barHeight = CGFloat(lineCount) * lineHeight + verticalPadding * 2
        let edgeMargin: CGFloat = 32

        let yPos: CGFloat = (snapshot.positionId == 1)
            ? (screenSize.height - barHeight - edgeMargin)
            : edgeMargin

        barContainer.frame = NSRect(x: horizontalMargin, y: yPos, width: barWidth, height: barHeight)
        barContainer.layer?.backgroundColor = NSColor.fromHex(snapshot.bg).withAlphaComponent(0.94).cgColor
        barContainer.layer?.borderColor = NSColor.fromHex(snapshot.border).cgColor

        textField.font = NSFont.systemFont(ofSize: fontPt, weight: .semibold)
        textField.textColor = NSColor.fromHex(snapshot.fg)
        textField.maximumNumberOfLines = snapshot.maxLines
        textField.stringValue = snapshot.lines.joined(separator: "\n")
        textField.frame = NSRect(
            x: 28,
            y: verticalPadding * 0.75,
            width: barWidth - 56,
            height: barHeight - verticalPadding * 1.2
        )

        let shouldShow = snapshot.visible && !snapshot.lines.isEmpty
        if shouldShow != lastVisible {
            lastVisible = shouldShow
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = shouldShow ? 0.14 : 0.45
                self.animator().alphaValue = shouldShow ? 1.0 : 0.0
            }
        }
        if shouldShow {
            self.orderFrontRegardless()
        }
    }
}
