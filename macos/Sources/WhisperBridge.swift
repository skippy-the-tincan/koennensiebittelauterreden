import Foundation

final class WhisperBridge {
    private var process: Process?
    private var stdoutPipe: Pipe?
    private var stderrPipe: Pipe?
    private var buffer = ""
    private(set) var isRunning = false

    var onLine: ((String) -> Void)?
    var onStatus: ((String) -> Void)?

    static func defaultModelsDirectory() -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent("KoennenSieBitteLauterReden/models", isDirectory: true)
    }

    static func findWhisperStreamBinary() -> String? {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let localBin = appSupport.appendingPathComponent("KoennenSieBitteLauterReden/bin/whisper-stream").path
        let candidates = [
            "/opt/homebrew/bin/whisper-stream",
            "/usr/local/bin/whisper-stream",
            localBin,
            "/opt/homebrew/bin/stream"
        ]
        for path in candidates {
            if FileManager.default.isExecutableFile(atPath: path) {
                return path
            }
        }
        return nil
    }

    static func findDefaultModelPath() -> String? {
        let dir = defaultModelsDirectory()
        let candidates = [
            dir.appendingPathComponent("ggml-small.bin").path,
            dir.appendingPathComponent("ggml-medium.bin").path,
            dir.appendingPathComponent("ggml-base.bin").path
        ]
        for path in candidates {
            if FileManager.default.fileExists(atPath: path) {
                return path
            }
        }
        return nil
    }

    func start(modelPath: String, prompt: String) {
        stop()
        guard let bin = WhisperBridge.findWhisperStreamBinary() else {
            onStatus?("[!] whisper-stream nicht gefunden. Bitte scripts/setup-whisper-mac.sh ausfuehren.")
            return
        }
        guard FileManager.default.fileExists(atPath: modelPath) else {
            onStatus?("[!] GGML-Modell nicht gefunden: \(modelPath)")
            return
        }

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: bin)
        var args = [
            "-m", modelPath,
            "-l", "de",
            "--step", "1000",
            "--length", "5000",
            "-t", "4"
        ]
        if !prompt.isEmpty {
            args.append(contentsOf: ["--prompt", prompt])
        }
        proc.arguments = args

        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        outPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let chunk = String(data: data, encoding: .utf8) else { return }
            self?.consumeRawOutput(chunk)
        }

        errPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let chunk = String(data: data, encoding: .utf8) else { return }
            if chunk.contains("error") || chunk.contains("failed") {
                DispatchQueue.main.async {
                    self?.onStatus?("[!] Whisper: \(chunk.trimmingCharacters(in: .whitespacesAndNewlines))")
                }
            }
        }

        proc.terminationHandler = { [weak self] p in
            DispatchQueue.main.async {
                self?.isRunning = false
                self?.onStatus?("[--] whisper-stream beendet (Code \(p.terminationStatus))")
            }
        }

        do {
            try proc.run()
            self.process = proc
            self.stdoutPipe = outPipe
            self.stderrPipe = errPipe
            self.isRunning = true
            onStatus?("[OK] whisper-stream aktiv (M1 Metal, Deutsch)")
        } catch {
            onStatus?("[!] Start fehlgeschlagen: \(error.localizedDescription)")
        }
    }

    func stop() {
        stdoutPipe?.fileHandleForReading.readabilityHandler = nil
        stderrPipe?.fileHandleForReading.readabilityHandler = nil
        if let proc = process, proc.isRunning {
            proc.terminate()
        }
        process = nil
        stdoutPipe = nil
        stderrPipe = nil
        isRunning = false
        buffer = ""
    }

    private func stripAnsi(_ s: String) -> String {
        s.replacingOccurrences(of: "\u{001B}\[[0-9;]*[A-Za-z]", with: "", options: .regularExpression)
    }

    private func consumeRawOutput(_ raw: String) {
        let cleaned = stripAnsi(raw).replacingOccurrences(of: "\r", with: "\n")
        buffer.append(cleaned)
        let parts = buffer.components(separatedBy: "\n")
        if parts.count > 1 {
            for i in 0..<(parts.count - 1) {
                let line = parts[i].trimmingCharacters(in: .whitespacesAndNewlines)
                if !line.isEmpty && !line.hasPrefix("whisper_") && !line.hasPrefix("init:") {
                    DispatchQueue.main.async {
                        self.onLine?(line)
                    }
                }
            }
            buffer = parts.last ?? ""
        }
    }
}
