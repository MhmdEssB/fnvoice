import AVFoundation
import Foundation

/// Transcribes whole files with TinyASR (meetings), next to live dictation.
/// Separate engine: a meeting being transcribed does not block dictation.
/// `@unchecked Sendable`: all the state is protected by `queue`.
final class LocalTranscriber: @unchecked Sendable {
    static let shared = LocalTranscriber()

    /// Only used from `queue`.
    private let engine = TinyASREngine()
    private var usage = 0
    private let queue = DispatchQueue(label: "com.mhmdessb.fnvoice.tinyasr.files", qos: .userInitiated)

    private init() {}

    func transcribe(_ url: URL, language: String, terms: [String]) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { [self] in
                continuation.resume(with: Result {
                    try engine.transcribe(Self.samples(of: url), language: language, terms: terms)
                })
                // The model leaves the memory after a minute without a file.
                usage += 1
                let seen = usage
                queue.asyncAfter(deadline: .now() + 60) { [self] in
                    if usage == seen { engine.unload() }
                }
            }
        }
    }

    /// Reads a file that is already 16 kHz mono (dictations and meetings).
    static func samples(of url: URL) throws -> [Float] {
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        guard file.length > 0 else { return [] }
        guard format.sampleRate == 16_000,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(file.length))
        else { throw TinyASRError(message: tr("Unreadable recording", "Enregistrement illisible")) }
        try file.read(into: buffer)
        guard let channel = buffer.floatChannelData?[0] else { return [] }
        return Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
    }
}
