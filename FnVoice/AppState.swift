import Combine
import SwiftUI

@MainActor
final class AppState: ObservableObject {
    @Published var isRecording = false
    @Published var isTranscribing = false
    @Published var lastError: String?
    @Published var hasAPIKey: Bool
    /// True when the last transcription failed and the audio is still available.
    @Published var canRetry = false
    /// True when macOS does not let FnVoice paste the text for you.
    @Published var needsAccessibility = false

    let audioRecorder = AudioRecorder()
    let keyboardService = KeyboardService()

    private let settings = AppSettings.shared
    private let live = LiveDictation.shared
    private var subscriptions: Set<AnyCancellable> = []
    private var pendingAudioURL: URL?
    /// App to paste into for a dictation made with an online model.
    private var recordingTarget: NSRunningApplication?
    /// Latest delivery in progress: the next one waits until it is pasted.
    private var delivery: Task<Void, Never>?
    /// Live dictations being reviewed online.
    private var proofreading = 0

    /// A key is only missing when an online model is selected.
    var needsAPIKey: Bool { !settings.usesLocalModel && !hasAPIKey }

    init() {
        hasAPIKey = KeychainHelper.shared.hasAPIKey

        // Push-to-talk: Fn pressed = record, Fn released = transcribe
        keyboardService.onFnPressed = { [weak self] in
            Task { @MainActor in
                self?.startRecording()
            }
        }

        keyboardService.onFnReleased = { [weak self] in
            Task { @MainActor in
                self?.stopRecordingAndTranscribe()
            }
        }

        keyboardService.onFnShortcut = { [weak self] in
            Task { @MainActor in
                self?.cancelRecording()
            }
        }

        connectLiveDictation()

        // Start monitoring the keyboard
        keyboardService.startMonitoring()

        // Check the accessibility permissions
        if !TextInjector.hasAccessibilityPermission() {
            needsAccessibility = true
            TextInjector.requestAccessibilityPermission()
        }

        // Sort the learned terms that do not have a domain yet
        Task { await VocabularyService.shared.classifyPendingTerms() }
    }

    // MARK: - Live dictation (TinyASR)

    private func connectLiveDictation() {
        live.onError = { [weak self] message in
            self?.lastError = message
            SoundService.shared.playErrorSound()
        }
        live.$phase.removeDuplicates().dropFirst().sink { [weak self] phase in
            self?.isRecording = phase == .listening
            self?.isTranscribing = phase == .finishing || (self?.proofreading ?? 0) > 0
            switch phase {
            case .listening: LiveBubble.shared.show()
            case .finishing: SoundService.shared.playStopSound()
            case .idle: LiveBubble.shared.hide()
            }
        }.store(in: &subscriptions)
        // The start sound means the microphone hears you: go ahead
        live.$isHearing.removeDuplicates().filter { $0 }.sink { _ in
            SoundService.shared.playStartSound()
        }.store(in: &subscriptions)
        // Model loaded ahead of time, or removed from memory when an online model is selected
        settings.$modelID.removeDuplicates().filter { $0 != Constants.localModelID }.sink { _ in
            Task { await ModelCatalog.shared.refresh() }
        }.store(in: &subscriptions)
        settings.$modelID.combineLatest(settings.$language).sink { [weak self] model, language in
            if model != Constants.localModelID {
                self?.live.unload()
            } else if TinyASREngine.packs[language] != nil {
                self?.live.warmUp(language: language)
            }
        }.store(in: &subscriptions)
    }

    private func startLiveDictation() {
        lastError = nil
        canRetry = false
        needsAccessibility = !TextInjector.hasAccessibilityPermission()
        let target = NSWorkspace.shared.frontmostApplication
        live.start(language: settings.language, terms: VocabularyService.shared.localHints()) { [weak self] text in
            self?.deliverLive(text, into: target)
        }
    }

    /// Pastes the dictations in the order they were spoken, each into its own app.
    private func deliverLive(_ text: String, into target: NSRunningApplication?) {
        let local = VocabularyCorrector.correctLocally(text)
        let previous = delivery
        let online = settings.smartCorrection && hasAPIKey
        if online { proofreading += 1 }
        delivery = Task {
            let final = online ? await proofread(local) : local
            await previous?.value
            await deliver(final, into: target)
            if online {
                proofreading -= 1
                if live.phase == .idle { isTranscribing = proofreading > 0 }
            }
        }
    }

    /// Fn was part of a keyboard shortcut: forget what was just captured.
    private func cancelRecording() {
        if live.phase == .listening { return live.cancel() }
        guard live.phase == .idle, isRecording else { return }
        isRecording = false
        _ = audioRecorder.stopRecording()
        audioRecorder.cleanup()
    }

    // MARK: - Recording, then transcription (online models)

    private func startRecording() {
        // An online transcription still in progress must finish first
        if settings.usesLocalModel {
            if !isTranscribing || live.phase == .finishing || proofreading > 0 { startLiveDictation() }
            return
        }

        guard hasAPIKey else {
            lastError = tr("Add your OpenRouter key in Settings", "Configure ta clé OpenRouter dans les préférences")
            SoundService.shared.playErrorSound()
            return
        }

        guard !isTranscribing else { return }
        guard !isRecording else { return }

        // Start recording FIRST so the first words are captured
        do {
            try audioRecorder.startRecording()
            isRecording = true
            lastError = nil
            needsAccessibility = !TextInjector.hasAccessibilityPermission()
            canRetry = false
            pendingAudioURL = nil
            SoundService.shared.playStartSound()
        } catch {
            lastError = error.localizedDescription
            SoundService.shared.playErrorSound()
            return
        }

        // Capture the focused app AFTER (in parallel with the recording)
        recordingTarget = NSWorkspace.shared.frontmostApplication
    }

    private func stopRecordingAndTranscribe() {
        if live.phase != .idle { return live.stop() }
        guard isRecording else { return }
        isRecording = false

        guard let recording = audioRecorder.stopRecording() else {
            lastError = tr("No recording found", "Aucun enregistrement trouvé")
            SoundService.shared.playErrorSound()
            return
        }

        // Accidental Fn press: send nothing
        guard recording.duration >= Constants.minimumRecordingDuration else {
            audioRecorder.cleanup()
            return
        }

        SoundService.shared.playStopSound()
        transcribe(recording.url)
    }

    /// Retries the transcription of the last recording after an error.
    func retryLastRecording() {
        guard canRetry, !isTranscribing, !isRecording, let url = pendingAudioURL else { return }
        recordingTarget = NSWorkspace.shared.frontmostApplication
        transcribe(url)
    }

    private func transcribe(_ audioURL: URL) {
        isTranscribing = true
        lastError = nil
        canRetry = false
        pendingAudioURL = audioURL

        Task {
            do {
                let raw = try await TranscriptionService.shared.transcribe(audioURL: audioURL)
                let text = await proofread(VocabularyCorrector.correctLocally(raw))
                await delivery?.value
                await deliver(text, into: recordingTarget)
                isTranscribing = false
                pendingAudioURL = nil
                audioRecorder.cleanup()
            } catch {
                // The audio is kept until the next recording so a retry is possible
                lastError = error.localizedDescription
                isTranscribing = false
                canRetry = true
                SoundService.shared.playErrorSound()
            }
        }
    }

    /// Online review with the vocabulary, only when the user turned it on.
    private func proofread(_ text: String) async -> String {
        guard settings.smartCorrection, let apiKey = KeychainHelper.shared.getAPIKey() else { return text }
        let recent = HistoryService.shared.entries
            .filter { Date().timeIntervalSince($0.date) < 15 * 60 }
            .prefix(3).reversed().map(\.text).joined(separator: "\n")
        return await VocabularyCorrector.correct(
            text,
            context: String(recent.suffix(800)),
            apiKey: apiKey,
            strictPrivacy: settings.strictPrivacy
        )
    }

    /// Adds the text to the history and pastes it at the cursor.
    private func deliver(_ text: String, into target: NSRunningApplication?) async {
        guard !text.isEmpty else { return }
        HistoryService.shared.add(text)
        if !(await TextInjector.shared.inject(text: text, into: target)) {
            lastError = tr("Text copied. Paste it with Cmd+V. To paste automatically, allow FnVoice under Accessibility.", "Texte copié : colle-le avec Cmd+V. Pour le collage automatique, autorise FnVoice dans Accessibilité.")
            needsAccessibility = true
        }
        if settings.autoLearn {
            VocabularyService.shared.learn(from: text)
        }
    }

    func updateAPIKey(_ key: String) async -> Bool {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        let isValid = await TranscriptionService.shared.validateAPIKey(trimmed)
        if isValid {
            _ = KeychainHelper.shared.save(apiKey: trimmed)
            hasAPIKey = true
            lastError = nil
        }
        return isValid
    }

    func clearAPIKey() {
        KeychainHelper.shared.delete()
        hasAPIKey = false
    }
}
