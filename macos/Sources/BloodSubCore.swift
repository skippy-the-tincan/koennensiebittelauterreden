import Foundation

struct SubSnapshot: Codable {
    let state: String
    let stateSymbol: String
    let stateId: Int
    let visible: Bool
    let maxChars: Int
    let maxLines: Int
    let silenceTimeoutMs: Int
    let silenceRemainingMs: Int
    let fontSize: String
    let fontSizeId: Int
    let fontPt: Int
    let position: String
    let positionId: Int
    let themeId: Int
    let themeName: String
    let bg: String
    let fg: String
    let dim: String
    let border: String
    let chunkCount: Int
    let glossaryCount: Int
    let scriptHintCount: Int
    let lastChunk: String
    let whisperPrompt: String
    let lines: [String]
    let scriptHints: [String]
}

final class BloodSubCore {
    private var stateBuf = [UInt8](repeating: 0, count: 65536)
    private let lock = NSLock()
    var onSnapshot: ((SubSnapshot) -> Void)?

    private(set) var latestSnapshot: SubSnapshot?

    init() {
        _ = stateBuf.withUnsafeMutableBufferPointer { st in
            sub_init(st.baseAddress, st.count)
        }
        refresh()
    }

    private func nowMs() -> UInt64 {
        UInt64(Date().timeIntervalSince1970 * 1000.0)
    }

    func pushChunk(_ text: String) {
        let bytes = Array(text.utf8)
        guard !bytes.isEmpty else { return }
        lock.lock()
        _ = stateBuf.withUnsafeMutableBufferPointer { st in
            bytes.withUnsafeBufferPointer { b in
                sub_push_chunk(st.baseAddress, st.count, b.baseAddress, b.count, nowMs())
            }
        }
        lock.unlock()
        refresh()
    }

    func pushManual(_ text: String) {
        let bytes = Array(text.utf8)
        guard !bytes.isEmpty else { return }
        lock.lock()
        _ = stateBuf.withUnsafeMutableBufferPointer { st in
            bytes.withUnsafeBufferPointer { b in
                sub_push_manual(st.baseAddress, st.count, b.baseAddress, b.count, nowMs())
            }
        }
        lock.unlock()
        refresh()
    }

    func tick() {
        lock.lock()
        _ = stateBuf.withUnsafeMutableBufferPointer { st in
            sub_tick_ms(st.baseAddress, st.count, nowMs())
        }
        lock.unlock()
        refresh()
    }

    func setState(_ stateId: UInt32) {
        lock.lock()
        _ = stateBuf.withUnsafeMutableBufferPointer { st in
            sub_set_state(st.baseAddress, st.count, stateId, nowMs())
        }
        lock.unlock()
        refresh()
    }

    func togglePredigtLive() {
        let isLive = (latestSnapshot?.stateId ?? 1) == 0
        setState(isLive ? 1 : 0) // 0 = LIVE, 1 = PAUSE (Standby)
    }

    func clear() {
        lock.lock()
        _ = stateBuf.withUnsafeMutableBufferPointer { st in
            sub_clear(st.baseAddress, st.count, nowMs())
        }
        lock.unlock()
        refresh()
    }

    func setLayout(
        maxChars: UInt32,
        maxLines: UInt32,
        silenceTimeoutMs: UInt32,
        fontSizeId: UInt32,
        positionId: UInt32,
        themeId: UInt32
    ) {
        lock.lock()
        _ = stateBuf.withUnsafeMutableBufferPointer { st in
            sub_set_layout(
                st.baseAddress,
                st.count,
                maxChars,
                maxLines,
                silenceTimeoutMs,
                fontSizeId,
                positionId,
                themeId
            )
        }
        lock.unlock()
        refresh()
    }

    func loadGlossaryFile(at url: URL) -> Int {
        guard let content = try? String(contentsOf: url, encoding: .utf8) else { return 0 }
        var loaded = 0
        for rawLine in content.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") { continue }
            let bytes = Array(line.utf8)
            lock.lock()
            let n = stateBuf.withUnsafeMutableBufferPointer { st in
                bytes.withUnsafeBufferPointer { b in
                    sub_load_glossary_line(st.baseAddress, st.count, b.baseAddress, b.count)
                }
            }
            lock.unlock()
            if n > 0 { loaded += 1 }
        }
        refresh()
        return loaded
    }

    func loadScriptFile(at url: URL) -> Bool {
        guard let content = try? String(contentsOf: url, encoding: .utf8) else { return false }
        let bytes = Array(content.utf8)
        lock.lock()
        let n = stateBuf.withUnsafeMutableBufferPointer { st in
            bytes.withUnsafeBufferPointer { b in
                sub_load_script(st.baseAddress, st.count, b.baseAddress, b.count)
            }
        }
        lock.unlock()
        refresh()
        return n > 0
    }

    func buildWhisperPrompt() -> String {
        var out = [UInt8](repeating: 0, count: 1024)
        lock.lock()
        let n = stateBuf.withUnsafeBufferPointer { st in
            out.withUnsafeMutableBufferPointer { o in
                sub_build_whisper_prompt(st.baseAddress, st.count, o.baseAddress, o.count)
            }
        }
        lock.unlock()
        guard n > 0 else { return "Gottesdienst, Predigt, Neckarwestheim." }
        return String(decoding: out.prefix(Int(n)), as: UTF8.self)
    }

    func refresh() {
        var out = [UInt8](repeating: 0, count: 16384)
        lock.lock()
        let n = stateBuf.withUnsafeBufferPointer { st in
            out.withUnsafeMutableBufferPointer { o in
                sub_render_json(st.baseAddress, st.count, o.baseAddress, o.count)
            }
        }
        lock.unlock()
        guard n > 0 else { return }
        let data = Data(out.prefix(Int(n)))
        if let snap = try? JSONDecoder().decode(SubSnapshot.self, from: data) {
            DispatchQueue.main.async {
                self.latestSnapshot = snap
                self.onSnapshot?(snap)
            }
        }
    }
}
