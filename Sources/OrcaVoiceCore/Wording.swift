import Foundation

/// Chooses between what was on screen when the person fell silent and the recognizer's final wording.
public enum Wording {
    /// The final wording can arrive in several pieces. This says whether all of it is likely here.
    public static func isWhole(_ final: String, before: String) -> Bool {
        letters(final).count >= letters(before).count
    }

    /// The final wording is the better one, unless it is only a piece of what was already heard.
    public static func best(final: String, before: String) -> String {
        let final = tidy(final), before = tidy(before)
        let ending = letters(final), heard = letters(before)
        let isPiece = ending.count < heard.count && (heard.contains(ending) || ending.count * 2 <= heard.count)
        return isPiece ? before : final
    }

    /// After an interruption the recognizer can leave stray marks at the front.
    private static func tidy(_ text: String) -> String {
        String(text.drop { $0.isWhitespace || $0.isPunctuation }).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func letters(_ text: String) -> String {
        String(text.lowercased().filter { $0.isLetter || $0.isNumber })
    }
}
