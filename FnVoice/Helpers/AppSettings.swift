import Foundation

/// User settings, stored in the app preferences.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard

    @Published var modelID: String {
        didSet {
            defaults.set(modelID, forKey: "modelID")
            // TinyASR transcribes one language at a time and does not guess it
            if usesLocalModel, TinyASREngine.packs[language] == nil { language = Self.localLanguage }
        }
    }

    /// True when the voice is transcribed on this Mac, without the Internet.
    var usesLocalModel: Bool { Constants.isLocal(modelID) }

    /// ISO 639-1 code, or "auto" for automatic detection.
    @Published var language: String {
        didSet { defaults.set(language, forKey: "language") }
    }

    @Published var autoLearn: Bool {
        didSet { defaults.set(autoLearn, forKey: "autoLearn") }
    }

    /// Only use providers that do not retain data.
    @Published var strictPrivacy: Bool {
        didSet { defaults.set(strictPrivacy, forKey: "strictPrivacy") }
    }

    /// Review each transcription against the glossary with a small language model.
    @Published var smartCorrection: Bool {
        didSet { defaults.set(smartCorrection, forKey: "smartCorrection") }
    }

    /// Model that reviews dictations (see `Constants.correctionChoices`).
    @Published var correctionModelID: String {
        didSet { defaults.set(correctionModelID, forKey: "correctionModelID") }
    }

    /// Add a summary at the top of meeting transcripts.
    @Published var meetingSummary: Bool {
        didSet { defaults.set(meetingSummary, forKey: "meetingSummary") }
    }

    /// Languages offered for the selected model.
    var availableLanguages: [(code: String, name: String)] {
        usesLocalModel ? Self.languages.filter { TinyASREngine.packs[$0.code] != nil } : Self.languages
    }

    static let languages: [(code: String, name: String)] = [
        ("auto", tr("Auto-detect", "Détection automatique")),
        ("en", tr("English", "Anglais")),
        ("fr", tr("French", "Français")),
        ("es", tr("Spanish", "Espagnol")),
        ("de", tr("German", "Allemand")),
        ("it", tr("Italian", "Italien")),
        ("pt", tr("Portuguese", "Portugais")),
        ("ar", tr("Arabic", "Arabe")),
        ("tr", tr("Turkish", "Turc")),
        ("zh", tr("Chinese", "Chinois"))
    ]

    /// The system language when FnVoice supports it, otherwise automatic detection.
    static var systemLanguage: String {
        let code = Locale.current.language.languageCode?.identifier ?? "auto"
        return languages.contains { $0.code == code } ? code : "auto"
    }

    /// The system language when TinyASR knows it, otherwise English.
    static var localLanguage: String {
        TinyASREngine.packs[systemLanguage] == nil ? "en" : systemLanguage
    }

    private init() {
        // 2.5: Parakeet is replaced by TinyASR. Users who picked an online model keep it.
        if [nil, "", Constants.formerLocalModelID].contains(defaults.string(forKey: "modelID")) {
            defaults.set(Constants.localModelID, forKey: "modelID")
        }
        if Constants.isLocal(defaults.string(forKey: "modelID") ?? ""),
           TinyASREngine.packs[defaults.string(forKey: "language") ?? "auto"] == nil {
            defaults.set(Self.localLanguage, forKey: "language")
        }
        // Online review and summaries are now opt-in. They stay on for those who already used them with a key.
        if !defaults.bool(forKey: "onlineOptionsMigrated") {
            for key in ["smartCorrection", "meetingSummary"] where defaults.object(forKey: key) == nil {
                defaults.set(KeychainHelper.shared.hasAPIKey, forKey: key)
            }
            defaults.set(true, forKey: "onlineOptionsMigrated")
        }
        modelID = defaults.string(forKey: "modelID") ?? Constants.defaultModel
        language = defaults.string(forKey: "language") ?? AppSettings.systemLanguage
        autoLearn = defaults.object(forKey: "autoLearn") as? Bool ?? true
        strictPrivacy = defaults.bool(forKey: "strictPrivacy")
        smartCorrection = defaults.object(forKey: "smartCorrection") as? Bool ?? false
        meetingSummary = defaults.object(forKey: "meetingSummary") as? Bool ?? false
        let savedCorrection = defaults.string(forKey: "correctionModelID") ?? ""
        correctionModelID = Constants.correctionChoices.contains { $0.id == savedCorrection } ? savedCorrection : Constants.defaultCorrectionModel
    }

    // MARK: - Vocabulary limit accepted by each model

    /// Number of terms the model accepted last time (nil = never tried).
    func keytermCap(for model: String) -> Int? {
        (defaults.dictionary(forKey: "keytermCaps") as? [String: Int])?[model]
    }

    func setKeytermCap(_ cap: Int, for model: String) {
        var caps = defaults.dictionary(forKey: "keytermCaps") as? [String: Int] ?? [:]
        caps[model] = cap
        defaults.set(caps, forKey: "keytermCaps")
    }
}
