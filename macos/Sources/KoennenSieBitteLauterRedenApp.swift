import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var core: BloodSubCore!
    private var overlay: BeamerOverlayWindow!
    private var whisper: WhisperBridge!
    private var controlWindow: ControlWindow!
    private var tickTimer: Timer?
    private var globalKeyMonitor: Any?
    private var localKeyMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        core = BloodSubCore()
        overlay = BeamerOverlayWindow(screen: BeamerOverlayWindow.preferredBeamerScreen())
        whisper = WhisperBridge()
        controlWindow = ControlWindow(core: core, overlay: overlay, whisper: whisper)

        core.onSnapshot = { [weak self] snap in
            self?.overlay.apply(snapshot: snap)
            self?.controlWindow.update(snapshot: snap)
        }

        whisper.onLine = { [weak self] line in
            self?.core.pushChunk(line)
        }

        whisper.onStatus = { [weak self] status in
            self?.controlWindow.updateWhisperStatus(status)
        }

        // Standard-Woerterbuch laden, falls im App-Support vorhanden
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let defaultGlossary = appSupport.appendingPathComponent("KoennenSieBitteLauterReden/glossary.txt")
        if FileManager.default.fileExists(atPath: defaultGlossary.path) {
            _ = core.loadGlossaryFile(at: defaultGlossary)
        }

        core.refresh()
        controlWindow.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        // 250ms Stille-Timer fuer sanftes Ausblenden ueber Keynote
        tickTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            self?.core.tick()
        }

        installHotkeys()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(onScreensChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
    }

    func applicationWillTerminate(_ notification: Notification) {
        tickTimer?.invalidate()
        whisper.stop()
        if let m = globalKeyMonitor { NSEvent.removeMonitor(m) }
        if let m = localKeyMonitor { NSEvent.removeMonitor(m) }
    }

    @objc private func onScreensChanged() {
        controlWindow.populateScreens()
        if let preferred = BeamerOverlayWindow.preferredBeamerScreen() {
            overlay.moveToScreen(preferred)
        }
    }

    private func handleHotkey(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        guard flags == [.command, .shift] else { return false }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "l":
            core.togglePredigtLive()
            return true
        case "p":
            core.setState(1) // PAUSE (Standby)
            return true
        case "x":
            core.clear()
            return true
        case "+", "=":
            controlWindow.stepFontSize(delta: 1)
            return true
        case "-":
            controlWindow.stepFontSize(delta: -1)
            return true
        default:
            return false
        }
    }

    private func installHotkeys() {
        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            _ = self?.handleHotkey(event)
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if self?.handleHotkey(event) == true { return nil }
            return event
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
