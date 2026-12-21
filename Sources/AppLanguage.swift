import Foundation

enum AppLanguage: String, CaseIterable {
    case system, korean = "ko", english = "en"

    // Teum has a single UI language. Only the main thread changes it, on launch or save.
    static var current: Self = .english

    init(defaults: UserDefaults) {
        self = defaults.string(forKey: "language").flatMap(Self.init(rawValue:)) ?? .system
    }

    var isKorean: Bool {
        switch self {
        case .system: return Self.systemIsKorean
        case .english: return false
        case .korean: return true
        }
    }

    private static let systemIsKorean = Bundle.preferredLocalizations(
        from: ["en", "ko"], forPreferences: Locale.preferredLanguages
    ).first == "ko"

    func text(_ english: String, _ korean: String) -> String {
        isKorean ? korean : english
    }
}

func localized(_ english: String, _ korean: String) -> String {
    AppLanguage.current.text(english, korean)
}
