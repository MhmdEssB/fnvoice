import CTinyASR
import Foundation

/// Text recognised so far: the settled part, then the part that may still change.
struct LiveText: Equatable {
    var settled = ""
    var pending = ""

    var isEmpty: Bool { settled.isEmpty && pending.isEmpty }
}

struct TinyASRError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// Wrapper around the TinyASR engine (Telegram): everything runs on the Mac.
/// An engine does not support concurrent calls: always use it from a single queue.
final class TinyASREngine {
    /// Language from Settings -> model pack that contains it.
    static let packs = [
        "fr": "fr-de", "de": "fr-de",
        "en": "en-es-it-pt", "es": "en-es-it-pt", "it": "en-es-it-pt", "pt": "en-es-it-pt",
        "ar": "ar", "tr": "tr-az", "zh": "zh"
    ]

    /// How strongly the vocabulary is favoured. At the engine's default, unusual names were still misspelled;
    /// at 2.5 they are recognised and ordinary words that sound alike are left alone.
    private static let termWeight: Float = 2.5

    private struct Word: Decodable {
        let text: String
        let join: Bool?
    }

    private struct Event: Decodable {
        let type: String
        let words: [Word]?
        let open: [Word]?
        let tail: [Word]?
    }

    private static let folder = Bundle.main.resourceURL!.appendingPathComponent("tinyasr", isDirectory: true)

    private var models: OpaquePointer?
    private var loadedPack: String?
    private var session: OpaquePointer?
    private var text = LiveText()

    deinit { unload() }

    /// Loads the pack of the language unless it is already in memory (under 0.1 s).
    func load(_ language: String) throws {
        guard let pack = Self.packs[language] else {
            throw TinyASRError(message: tr("TinyASR does not know this language. Pick another one in Settings.", "TinyASR ne connaît pas cette langue : choisis-en une autre dans les préférences"))
        }
        guard loadedPack != pack else { return }
        unload()

        var error = [CChar](repeating: 0, count: 512)
        let asr = Self.folder.appendingPathComponent("\(pack).tzf").path
        let vad = Self.folder.appendingPathComponent("silero_vad.onnx").path
        guard let loaded = tinyasr_load_file(asr, vad, &error, error.count) else {
            throw TinyASRError(message: tr("TinyASR could not be loaded: \(Self.string(error))", "TinyASR n'a pas pu être chargé : \(Self.string(error))"))
        }
        // Optional: without this file, the text comes out as a single paragraph.
        _ = tinyasr_set_para_file(loaded, Self.folder.appendingPathComponent("tinypar.tpar").path, &error, error.count)
        tinyasr_set_threads(loaded, Self.performanceCores)
        models = loaded
        loadedPack = pack
    }

    func unload() {
        cancel()
        tinyasr_free(models)
        models = nil
        loadedPack = nil
    }

    // MARK: - Live

    /// `terms`: names and acronyms to favour (the engine keeps 32 at most).
    func begin(language: String, terms: [String]) throws {
        try load(language)
        cancel()
        var error = [CChar](repeating: 0, count: 512)
        guard let opened = tinyasr_session_new(models, language, nil, 0, 0, &error, error.count) else {
            throw TinyASRError(message: tr("The transcription could not start: \(Self.string(error))", "La transcription n'a pas pu démarrer : \(Self.string(error))"))
        }
        if !terms.isEmpty { tinyasr_session_set_context(opened, nil, terms.joined(separator: "\n"), nil, Self.termWeight) }
        session = opened
    }

    /// Feeds audio (16 kHz, mono) and returns the text if it changed.
    func push(_ samples: [Float]) -> LiveText? {
        guard let session, !samples.isEmpty else { return nil }
        return apply(tinyasr_session_push(session, samples, samples.count))
    }

    /// Ends the current sentence, rereads the whole dictation and returns the final text.
    func finish() -> String {
        guard let session else { return "" }
        let live = Self.join(text)
        _ = apply(tinyasr_session_finish(session))
        // A sentence left hanging stays in the pending part: nothing is lost.
        let final = Self.join(text)
        cancel()
        // If the second pass returns nothing, what was displayed must not vanish.
        return final.isEmpty ? live : final
    }

    func cancel() {
        tinyasr_session_free(session)
        session = nil
        text = LiveText()
    }

    // MARK: - Whole file

    func transcribe(_ samples: [Float], language: String, terms: [String]) throws -> String {
        try load(language)
        var error = [CChar](repeating: 0, count: 512)
        guard let file = tinyasr_file_new(models, language, 0, &error, error.count) else {
            throw TinyASRError(message: tr("The transcription could not start: \(Self.string(error))", "La transcription n'a pas pu démarrer : \(Self.string(error))"))
        }
        defer { tinyasr_file_free(file) }
        if !terms.isEmpty { tinyasr_file_set_context(file, nil, terms.joined(separator: "\n"), nil, Self.termWeight) }

        var result = ""
        func drain() {
            while let json = tinyasr_file_next(file) {
                let words = (try? JSONDecoder().decode([Word].self, from: Data(String(cString: json).utf8))) ?? []
                result = Self.write(words, after: result)
            }
        }
        for start in stride(from: 0, to: samples.count, by: 16_000) {
            let end = min(start + 16_000, samples.count)
            samples[start..<end].withUnsafeBufferPointer { tinyasr_file_push(file, $0.baseAddress, $0.count) }
            drain()
        }
        tinyasr_file_finish(file)
        drain()
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Reading the results

    private func apply(_ json: UnsafePointer<CChar>?) -> LiveText? {
        guard let json,
              let events = try? JSONDecoder().decode([Event].self, from: Data(String(cString: json).utf8))
        else { return nil }

        let before = text
        for event in events {
            switch event.type {
            case "commit":
                text.settled = Self.write(event.words ?? [], after: text.settled)
                text.pending = ""
            case "replace":
                text.settled = Self.write(event.words ?? [], after: "")
                text.pending = ""
            case "partial":
                text.pending = Self.write((event.open ?? []) + (event.tail ?? []), after: "")
            default:
                break
            }
        }
        return text == before ? nil : text
    }

    private static func write(_ words: [Word], after start: String) -> String {
        var result = start
        for word in words {
            let glued = word.join == true || result.isEmpty || result.last?.isNewline == true
            result += glued ? word.text : " " + word.text
        }
        return result
    }

    private static func join(_ text: LiveText) -> String {
        let needsSpace = !text.settled.isEmpty && !text.pending.isEmpty && text.settled.last?.isWhitespace != true
        return (text.settled + (needsSpace ? " " : "") + text.pending).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func string(_ buffer: [CChar]) -> String {
        buffer.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
    }

    private static let performanceCores: UInt32 = {
        var count: Int32 = 0
        var size = MemoryLayout<Int32>.size
        return sysctlbyname("hw.perflevel0.physicalcpu", &count, &size, nil, 0) == 0 && count > 0 ? UInt32(count) : 1
    }()
}
