import AppKit

final class ControlWindow: NSWindow {
    private let core: BloodSubCore
    private let overlay: BeamerOverlayWindow
    private let whisper: WhisperBridge

    private let statusLabel = NSTextField(labelWithString: "[PAUSE] Standby (Lieder / vor der Predigt)")
    private let liveToggleBtn = NSButton(title: "Predigt: LIVE einschalten (Cmd+Shift+L)", target: nil, action: nil)
    private let whisperBtn = NSButton(title: "Mikrofon / Whisper starten", target: nil, action: nil)
    private let screenPopup = NSPopUpButton()
    private let themePopup = NSPopUpButton()
    private let posPopup = NSPopUpButton()
    private let fontPopup = NSPopUpButton()
    private let silencePopup = NSPopUpButton()
    private let previewLabel = NSTextField(wrappingLabelWithString: "Vorschau: (Standby - Overlay unsichtbar)")
    private let promptLabel = NSTextField(wrappingLabelWithString: "Whisper-Prompt: Standard")
    private let manualInput = NSTextField(string: "")
    private let whisperStatusLabel = NSTextField(labelWithString: "Whisper: bereit")

    private var currentMaxChars: UInt32 = 52
    private var currentMaxLines: UInt32 = 2
    private var currentSilenceMs: UInt32 = 8000
    private var currentFontId: UInt32 = 2
    private var currentPosId: UInt32 = 0
    private var currentThemeId: UInt32 = 0

    init(core: BloodSubCore, overlay: BeamerOverlayWindow, whisper: WhisperBridge) {
        self.core = core
        self.overlay = overlay
        self.whisper = whisper

        super.init(
            contentRect: NSRect(x: 60, y: 120, width: 640, height: 560),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )

        self.title = "Können Sie bitte lauter reden (Operator-Steuerung)"
        self.isReleasedWhenClosed = false
        setupUI()
        populateScreens()
    }

    private func setupUI() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 640, height: 560))
        self.contentView = root

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: root.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: root.bottomAnchor, constant: -16)
        ])

        statusLabel.font = NSFont.monospacedSystemFont(ofSize: 15, weight: .bold)
        stack.addArrangedSubview(statusLabel)

        // Hauptschalter: Ein Klick fuer Predigt LIVE / Standby PAUSE
        liveToggleBtn.bezelStyle = .rounded
        liveToggleBtn.font = NSFont.systemFont(ofSize: 15, weight: .bold)
        liveToggleBtn.target = self
        liveToggleBtn.action = #selector(onTogglePredigtLive)

        let btnClear = NSButton(title: "[--] Leeren (Cmd+Shift+X)", target: self, action: #selector(onClear))
        let btnStumm = NSButton(title: "[STUMM]", target: self, action: #selector(onStumm))
        let rowMain = NSStackView(views: [liveToggleBtn, btnStumm, btnClear])
        rowMain.spacing = 8
        stack.addArrangedSubview(rowMain)

        // Beamer-Monitor & Whisper
        screenPopup.target = self
        screenPopup.action = #selector(onScreenChanged)
        whisperBtn.target = self
        whisperBtn.action = #selector(onToggleWhisper)
        let rowBeamer = NSStackView(views: [NSTextField(labelWithString: "Beamer:"), screenPopup, whisperBtn])
        rowBeamer.spacing = 8
        stack.addArrangedSubview(rowBeamer)

        whisperStatusLabel.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        stack.addArrangedSubview(whisperStatusLabel)

        // Predigtskript & Woerterbuch laden
        let btnScript = NSButton(title: "Predigtskript laden (.txt / .md)...", target: self, action: #selector(onLoadScript))
        let btnGlossary = NSButton(title: "Wörterbuch laden (glossary.txt)...", target: self, action: #selector(onLoadGlossary))
        let rowFiles = NSStackView(views: [btnScript, btnGlossary])
        rowFiles.spacing = 8
        stack.addArrangedSubview(rowFiles)

        promptLabel.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        promptLabel.maximumNumberOfLines = 2
        stack.addArrangedSubview(promptLabel)

        // Layout-Optionen: Schrift, Position, Kontrast, Stille-Timeout
        fontPopup.addItems(withTitles: ["Schrift: Klein (32pt)", "Schrift: Mittel (44pt)", "Schrift: Groß (56pt)", "Schrift: Sehr groß (68pt)"])
        fontPopup.selectItem(at: 2)
        fontPopup.target = self
        fontPopup.action = #selector(onLayoutChanged)

        posPopup.addItems(withTitles: ["Position: Unten", "Position: Oben"])
        posPopup.selectItem(at: 0)
        posPopup.target = self
        posPopup.action = #selector(onLayoutChanged)

        let rowLayout1 = NSStackView(views: [fontPopup, posPopup])
        rowLayout1.spacing = 8
        stack.addArrangedSubview(rowLayout1)

        themePopup.addItems(withTitles: ["Beamer Weiß/Schwarz", "Beamer Gelb/Schwarz", "Mono Blau", "Mono Grün", "Mono Rot"])
        themePopup.selectItem(at: 0)
        themePopup.target = self
        themePopup.action = #selector(onLayoutChanged)

        silencePopup.addItems(withTitles: ["Stille-Ausblenden: 6s", "Stille-Ausblenden: 8s", "Stille-Ausblenden: 10s", "Stille-Ausblenden: 15s"])
        silencePopup.selectItem(at: 1)
        silencePopup.target = self
        silencePopup.action = #selector(onLayoutChanged)

        let rowLayout2 = NSStackView(views: [themePopup, silencePopup])
        rowLayout2.spacing = 8
        stack.addArrangedSubview(rowLayout2)

        // Manuelle Einblendung
        manualInput.placeholderString = "Kurze manuelle Ansage (z. B. Gesangbuch Nr. 321)..."
        manualInput.widthAnchor.constraint(equalToConstant: 440).isActive = true
        let btnSendManual = NSButton(title: "Einblenden", target: self, action: #selector(onSendManual))
        let rowManual = NSStackView(views: [manualInput, btnSendManual])
        rowManual.spacing = 8
        stack.addArrangedSubview(rowManual)

        // Live-Vorschau
        previewLabel.font = NSFont.monospacedSystemFont(ofSize: 13, weight: .medium)
        previewLabel.maximumNumberOfLines = 4
        stack.addArrangedSubview(previewLabel)

        let hints = NSTextField(labelWithString: "Kurzbefehle: Cmd+Shift+L Predigt LIVE/PAUSE | Cmd+Shift+X Leeren | Cmd+Shift++/- Schriftgröße")
        hints.font = NSFont.systemFont(ofSize: 11)
        hints.textColor = .secondaryLabelColor
        stack.addArrangedSubview(hints)
    }

    func populateScreens() {
        screenPopup.removeAllItems()
        for (idx, s) in NSScreen.screens.enumerated() {
            let tag = idx == 0 ? "Hauptbildschirm" : "Beamer / Extern \(idx)"
            screenPopup.addItem(withTitle: "\(tag) (\(Int(s.frame.width))x\(Int(s.frame.height)))")
        }
        if NSScreen.screens.count > 1 {
            screenPopup.selectItem(at: 1)
        }
    }

    func update(snapshot: SubSnapshot) {
        let isLive = snapshot.stateId == 0
        statusLabel.stringValue = "\(snapshot.stateSymbol) \(snapshot.state) | Chunks: \(snapshot.chunkCount) | Skript-Begriffe: \(snapshot.scriptHintCount) | Wörterbuch: \(snapshot.glossaryCount)"
        liveToggleBtn.title = isLive
            ? "Predigt: LIVE beenden -> PAUSE (Cmd+Shift+L)"
            : "Predigt: LIVE einschalten (Cmd+Shift+L)"
        promptLabel.stringValue = "Whisper-Prompt: \(snapshot.whisperPrompt)"
        if snapshot.visible && !snapshot.lines.isEmpty {
            previewLabel.stringValue = "Beamer aktiv:\n" + snapshot.lines.joined(separator: "\n")
        } else {
            previewLabel.stringValue = "Beamer frei (Keynote komplett sichtbar)"
        }
    }

    func updateWhisperStatus(_ msg: String) {
        whisperStatusLabel.stringValue = msg
        whisperBtn.title = whisper.isRunning ? "Mikrofon / Whisper stoppen" : "Mikrofon / Whisper starten"
    }

    func stepFontSize(delta: Int) {
        let next = max(0, min(3, Int(currentFontId) + delta))
        currentFontId = UInt32(next)
        fontPopup.selectItem(at: next)
        pushLayout()
    }

    private func pushLayout() {
        core.setLayout(
            maxChars: currentMaxChars,
            maxLines: currentMaxLines,
            silenceTimeoutMs: currentSilenceMs,
            fontSizeId: currentFontId,
            positionId: currentPosId,
            themeId: currentThemeId
        )
    }

    @objc private func onTogglePredigtLive() {
        core.togglePredigtLive()
    }

    @objc private func onStumm() {
        core.setState(2)
    }

    @objc private func onClear() {
        core.clear()
    }

    @objc private func onScreenChanged() {
        let idx = screenPopup.indexOfSelectedItem
        if idx >= 0 && idx < NSScreen.screens.count {
            overlay.moveToScreen(NSScreen.screens[idx])
        }
    }

    @objc private func onToggleWhisper() {
        if whisper.isRunning {
            whisper.stop()
            updateWhisperStatus("[--] Whisper gestoppt")
            return
        }
        guard let model = WhisperBridge.findDefaultModelPath() else {
            updateWhisperStatus("[!] Kein deutsches Modell gefunden. Bitte scripts/setup-whisper-mac.sh ausfuehren.")
            return
        }
        let prompt = core.buildWhisperPrompt()
        whisper.start(modelPath: model, prompt: prompt)
        updateWhisperStatus(whisper.isRunning ? "[OK] Whisper aktiv (M1 Metal)" : whisperStatusLabel.stringValue)
    }

    @objc private func onLoadScript() {
        let panel = NSOpenPanel()
        panel.title = "Predigtskript laden (.txt oder .md)"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            if core.loadScriptFile(at: url) {
                updateWhisperStatus("[OK] Predigtskript geladen: \(url.lastPathComponent)")
                if whisper.isRunning, let model = WhisperBridge.findDefaultModelPath() {
                    whisper.start(modelPath: model, prompt: core.buildWhisperPrompt())
                }
            }
        }
    }

    @objc private func onLoadGlossary() {
        let panel = NSOpenPanel()
        panel.title = "Kirchen-Wörterbuch laden (glossary.txt)"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            let count = core.loadGlossaryFile(at: url)
            updateWhisperStatus("[OK] Wörterbuch geladen (\(count) Regeln aus \(url.lastPathComponent))")
        }
    }

    @objc private func onLayoutChanged() {
        currentFontId = UInt32(max(0, fontPopup.indexOfSelectedItem))
        currentPosId = UInt32(max(0, posPopup.indexOfSelectedItem))
        currentThemeId = UInt32(max(0, themePopup.indexOfSelectedItem))
        let silenceTable: [UInt32] = [6000, 8000, 10000, 15000]
        let sIdx = max(0, min(silenceTable.count - 1, silencePopup.indexOfSelectedItem))
        currentSilenceMs = silenceTable[sIdx]
        pushLayout()
    }

    @objc private func onSendManual() {
        let text = manualInput.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        core.pushManual(text)
        manualInput.stringValue = ""
    }
}
