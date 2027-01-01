import Foundation

/// The language of the app's own window. It is separate from the language of the conversation.
public enum Display {
    public static let key = "display"

    /// Until one is chosen, follow the Mac.
    public static var language: Language {
        if let chosen = UserDefaults.standard.string(forKey: key).flatMap(Language.init(rawValue:)) { return chosen }
        let preferred = Locale.preferredLanguages.first ?? ""
        return Language.allCases.first { preferred.hasPrefix($0.rawValue) } ?? .english
    }

    public static func text(_ japanese: String, _ english: String, _ chinese: String) -> String {
        switch language {
        case .japanese: japanese
        case .english: english
        case .chinese: chinese
        }
    }
}
