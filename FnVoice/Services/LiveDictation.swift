import AVFoundation
import Foundation

/// Dictation with TinyASR: the text appears while you speak, without the Internet.
@MainActor
final class LiveDictation: ObservableObject {
    static let shared = LiveDictation()

    enum Phase { case idle, listening, finishing }

    @Published private(set) var phase = Phase.idle
    @Published private(set) var text = LiveText()
    @Published private(set) var level: Float = 0
    /// True once the microphone delivers audio: words spoken before that would not be heard.
    @Published private(set) var isHearing = false

    var onError: ((String) -> Void)?

    /// Only used from `microphone.queue`.
    nonisolated(unsafe) private let microphone = LiveMicrophone()
    /// Only used from `queue`: the engine accepts one call at a time.
    nonisolated(unsafe) private let engine = TinyASREngine()
    private let queue = DispatchQueue(label: "com.mhmdessb.fnvoice.tinyasr", qos: .userInteractive)
    /// Dictation whose microphone is open, 0 if none. Only used from `microphone.queue`.
    nonisolated(unsafe) private var openDictation = 0
    private var current = 0
    /// What to do with the text of each dictation still open.
    private var handlers: [Int: (String) -> Void] = [:]
    private var startedAt = Date()

    private init() {}

    /// Loads the model ahead of time so the first dictation starts at once.
    func warmUp(language: String) {
        // Switching packs during a dictation would lose it: the next one loads the right pack.
        guard phase == .idle else { return }
        queue.async { [self] in
            do { try engine.load(language) } catch {
                DispatchQueue.main.async { self.onError?(error.localizedDescription) }
            }
        }
    }

    /// Frees the memory when an online model is selected.
    func unload() {
        guard phase == .idle else { return }
        queue.async { [self] in engine.unload() }
    }

    func start(language: String, terms: [String], onText: @escaping (String) -> Void) {
        guard phase != .listening else { return }
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
            onError?(AudioRecorder.RecordingError.noPermission.localizedDescription)
            return
        }
        let id = begin(language: language, terms: terms, onText: onText)
        microphone.queue.async { [self] in
            guard openDictation == id else { return }
            do {
                try microphone.start({ [weak self] samples, level in self?.receive(samples, level: level, id: id) },
                                     onLost: { [weak self] message in
                    DispatchQueue.main.async { self?.interrupt(message, id: id) }
                })
            } catch {
                DispatchQueue.main.async { self.fail(error.localizedDescription, id: id) }
            }
        }
    }

    /// Opens a dictation. If the previous one is still finishing, it is closed at once and kept.
    func begin(language: String, terms: [String], onText: @escaping (String) -> Void) -> Int {
        if phase == .finishing { close(current) }
        current += 1
        let id = current
        handlers[id] = onText
        text = LiveText()
        level = 0
        isHearing = false
        startedAt = Date()
        phase = .listening
        microphone.queue.async { [self] in
            openDictation = id
            queue.async { [self] in
                do { try engine.begin(language: language, terms: terms) } catch {
                    DispatchQueue.main.async { self.fail(error.localizedDescription, id: id) }
                }
            }
        }
        return id
    }

    nonisolated func receive(_ samples: [Float], level newLevel: Float, id: Int) {
        queue.async { [self] in
            let updated = engine.push(samples)
            DispatchQueue.main.async { [self] in
                guard id == current, phase != .idle else { return }
                if !isHearing { isHearing = true }
                level = newLevel
                if let updated { text = updated }
            }
        }
    }

    func stop() {
        guard phase == .listening else { return }
        // Accidental Fn press: nothing to transcribe
        guard Date().timeIntervalSince(startedAt) >= Constants.minimumRecordingDuration else { return cancel() }
        phase = .finishing
        // The microphone stays open briefly so the end of the last word is not cut.
        close(current, after: 0.4)
    }

    /// Drops the dictation without writing anything.
    func cancel() {
        guard phase == .listening else { return }
        close(current, keep: false)
        reset()
    }

    /// Closes the microphone and transcribes the end. No effect if this dictation is already closed.
    private func close(_ id: Int, after delay: TimeInterval = 0, keep: Bool = true) {
        microphone.queue.asyncAfter(deadline: .now() + delay) { [self] in
            guard openDictation == id else { return }
            openDictation = 0
            microphone.stop()
            queue.async { [self] in
                let final = keep ? engine.finish() : ""
                if !keep { engine.cancel() }
                DispatchQueue.main.async { [self] in
                    let deliver = handlers.removeValue(forKey: id)
                    if !final.isEmpty { deliver?(final) }
                    if id == current, phase == .finishing { reset() }
                }
            }
        }
    }

    /// The microphone disappeared along the way: keep what was already said.
    private func interrupt(_ message: String, id: Int) {
        guard id == current, phase != .idle else { return }
        phase = .finishing
        close(id)
        onError?(message)
    }

    private func fail(_ message: String, id: Int) {
        guard id == current, phase != .idle else { return }
        close(id, keep: false)
        reset()
        onError?(message)
    }

    private func reset() {
        phase = .idle
        text = LiveText()
        level = 0
    }
}
