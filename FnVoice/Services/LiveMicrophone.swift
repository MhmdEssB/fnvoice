import AVFoundation

/// Listens to the microphone and provides 16 kHz mono audio, the format TinyASR expects.
/// Call every method from `queue`.
final class LiveMicrophone {
    let queue = DispatchQueue(label: "com.mhmdessb.fnvoice.microphone", qos: .userInteractive)

    private var engine: AVAudioEngine?
    /// Changes with each dictation, so that a late retry never touches the next one.
    private var generation = 0
    private var observer: NSObjectProtocol?
    private var onSamples: (([Float], Float) -> Void)?
    private var onLost: ((String) -> Void)?

    /// `onLost` is called when the microphone disappears during a dictation and cannot be replaced.
    func start(_ onSamples: @escaping ([Float], Float) -> Void, onLost: @escaping (String) -> Void) throws {
        stop()
        generation += 1
        self.onSamples = onSamples
        self.onLost = onLost
        do {
            try connect()
        } catch {
            stop()
            throw error
        }
    }

    func stop() {
        disconnect()
        onSamples = nil
        onLost = nil
    }

    private func connect() throws {
        guard let onSamples else { return }
        // A new engine each time: it picks up the microphone currently selected on the Mac.
        let audio = AVAudioEngine()
        let format = audio.inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0,
              let target = AVAudioFormat(standardFormatWithSampleRate: 16000, channels: 1)
        else { throw TinyASRError(message: tr("No usable microphone was found.", "Aucun micro utilisable n'a été trouvé.")) }

        // No imposed format: the converter follows the audio actually received, even if the microphone just changed.
        var converter: AVAudioConverter?
        audio.inputNode.installTap(onBus: 0, bufferSize: 2048, format: nil) { buffer, _ in
            if converter?.inputFormat.sampleRate != buffer.format.sampleRate {
                converter = AVAudioFormat(standardFormatWithSampleRate: buffer.format.sampleRate, channels: 1)
                    .flatMap { AVAudioConverter(from: $0, to: target) }
            }
            guard let converter else { return }
            let mono = converter.inputFormat
            guard let samples = Self.convert(buffer, mono, target, converter), !samples.isEmpty else { return }
            let energy = samples.reduce(Float(0)) { $0 + $1 * $1 } / Float(samples.count)
            onSamples(samples, energy.squareRoot())
        }
        engine = audio

        // Plugging or unplugging a headset stops the engine: restart it on the new microphone.
        observer = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: audio, queue: nil
        ) { [weak self] _ in
            self?.queue.async {
                guard let self, self.engine === audio else { return }
                self.disconnect()
                self.reconnect(attempts: 5)
            }
        }

        audio.prepare()
        try audio.start()
    }

    /// The new microphone sometimes needs a moment to be ready.
    private func reconnect(attempts: Int) {
        guard onSamples != nil, engine == nil else { return }
        do {
            try connect()
        } catch {
            disconnect()
            guard attempts > 1 else {
                onLost?(tr("The microphone was lost during the dictation.", "Le micro a été perdu pendant la dictée."))
                return
            }
            let expected = generation
            queue.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                guard let self, self.generation == expected else { return }
                self.reconnect(attempts: attempts - 1)
            }
        }
    }

    private func disconnect() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
    }

    private static func convert(_ input: AVAudioPCMBuffer, _ mono: AVAudioFormat, _ target: AVAudioFormat,
                                  _ converter: AVAudioConverter) -> [Float]? {
        let n = Int(input.frameLength), channels = Int(input.format.channelCount)
        guard n > 0, let source = input.floatChannelData,
              let mixed = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: input.frameLength),
              let m = mixed.floatChannelData?[0]
        else { return nil }
        let interleaved = input.format.isInterleaved
        for i in 0..<n {
            var sum: Float = 0
            for v in 0..<channels { sum += interleaved ? source[0][i * channels + v] : source[v][i] }
            m[i] = sum / Float(channels)
        }
        mixed.frameLength = input.frameLength

        let capacity = AVAudioFrameCount(Double(n) * target.sampleRate / mono.sampleRate) + 64
        guard let output = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return nil }
        var given = false
        let state = converter.convert(to: output, error: nil) { _, status in
            if given {
                status.pointee = .noDataNow
                return nil
            }
            given = true
            status.pointee = .haveData
            return mixed
        }
        guard state != .error, let s = output.floatChannelData?[0] else { return nil }
        return Array(UnsafeBufferPointer(start: s, count: Int(output.frameLength)))
    }
}
