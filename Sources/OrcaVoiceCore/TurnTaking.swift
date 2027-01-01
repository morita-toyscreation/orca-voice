import Foundation

/// Decides when the person has finished talking, and when they mean to interrupt.
public struct TurnTaking: Sendable {
    private let language: Language
    private let words: Words

    public init(_ language: Language) {
        self.language = language
        words = Words.of(language)
    }

    /// Silence to wait for. A finished sentence is answered quickly; a thought left hanging is not.
    public func silenceNeeded(after text: String) -> TimeInterval {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines.union(.init(charactersIn: "、,，")))
        if t.isEmpty { return .infinity }
        if t.hasSuffix("？") || t.hasSuffix("?") { return 0.7 }
        let bare = (language.hasSpaces ? " " : "") + t.lowercased().trimmingCharacters(in: .init(charactersIn: "。.！!"))
        if words.hanging.contains(where: bare.hasSuffix) { return 2.0 }
        if words.closing.contains(where: bare.hasSuffix) { return 0.75 }
        // English has no closing words, but the recognizer writes a full stop.
        if language.hasSpaces, t.hasSuffix(".") || t.hasSuffix("!") { return 0.9 }
        return 1.2
    }

    /// Short listening noises ("うん", "はい") must not cut the agent off.
    public func isBackchannel(_ text: String) -> Bool {
        units(text).count < (language.hasSpaces ? 1 : 2) || matches(text, "^(\(words.backchannel))$")
    }

    /// A lone "あ" or "えっと" is a hesitation, or the recognizer guessing at silence. Never send it.
    public func isFillerOnly(_ text: String) -> Bool {
        units(text).isEmpty || matches(text, "^(\(words.filler))$")
    }

    /// The microphone can pick up the app's own voice. Such text is an echo, not an interruption.
    public func isEcho(_ heard: String, of spoken: String) -> Bool {
        let h = units(heard), s = units(spoken)
        guard h.count >= 2, s.count >= 2 else { return false }
        let said = Set(pairs(s)), mine = pairs(h)
        let share = Double(mine.filter(said.contains).count) / Double(mine.count)
        return share == 1 || (h.count >= 4 && share >= 0.7)
    }

    public func isInterruption(_ heard: String, whileSaying spoken: String) -> Bool {
        if isStopOnly(heard) || matches(heard, "^(\(words.stop))\(language.hasSpaces ? "\\b" : "")") { return true }
        return units(heard).count >= words.interruptionLength && !isBackchannel(heard) && !isEcho(heard, of: spoken)
    }

    /// The person only wants silence: stop talking and send nothing.
    public func isStopOnly(_ text: String) -> Bool {
        matches(text, "^(\(words.stop))(\(words.stopTail))*$")
    }

    /// Words in English, characters in Japanese and Chinese.
    private func units(_ text: String) -> [String] {
        if language.hasSpaces {
            return text.lowercased().filter { $0 != "'" && $0 != "’" }
                .split { !$0.isLetter && !$0.isNumber }.map(String.init)
        }
        return text.lowercased().filter { $0.isLetter || $0.isNumber || $0 == "ー" }.map(String.init)
    }

    private func pairs(_ units: [String]) -> [String] {
        zip(units, units.dropFirst()).map { $0 + " " + $1 }
    }

    private func matches(_ text: String, _ pattern: String) -> Bool {
        units(text).joined(separator: language.hasSpaces ? " " : "").range(of: pattern, options: .regularExpression) != nil
    }
}

private struct Words: Sendable {
    /// Endings that mean "I am not done", and "I am done".
    var hanging: [String], closing: [String]
    /// Regular expressions, without punctuation.
    var backchannel: String, filler: String, stop: String, stopTail: String
    var interruptionLength: Int

    static func of(_ language: Language) -> Words {
        switch language {
        case .japanese: japanese
        case .english: english
        case .chinese: chinese
        }
    }

    private static let japanese = Words(
        hanging: [
            "えっと", "えーと", "えー", "あの", "その", "なんか", "けど", "けれど", "ので", "から", "ですけど",
            "ですが", "たら", "とか", "とき", "が", "を", "に", "は", "の", "と", "で", "も", "し",
        ],
        closing: [
            "です", "ます", "ました", "ません", "ください", "下さい", "ですか", "ますか", "かな", "よね", "だね",
            "お願い", "お願いします", "して", "ほしい", "欲しい", "はい", "いいえ", "うん", "ありがとう", "オッケー", "ok",
        ],
        backchannel: "(うん|ううん|はい|ええ|へえ|へー|ほう|ふーん|ふん|なるほど|そう|そうなんだ|そっか|おお|あー|えー|んー|了解)+(ね|です|ですね)?",
        filler: "[あえおんう]|(あー|えー|うー|んー|うーん|あのー?|その|えと|えっと|えーと|えーっと)+",
        stop: "ストップ|ちょっと待って|待って|止めて|やめて|もういい|静かにして", stopTail: "ください|て",
        interruptionLength: 4)

    private static let english = Words(
        hanging: [
            " and", " but", " so", " or", " because", " if", " then", " the", " a", " an", " to", " of", " with", " for",
            " my", " um", " uh", " like", " well", " when", " which",
        ],
        closing: [" please", " thanks", " thank you", " yes", " no", " okay", " ok"],
        backchannel: "((yeah|yes|yep|yup|okay|ok|right|sure|uh huh|mm hmm|mhm|mm|hmm|hm|ah|oh|i see|got it|wow|cool|nice|great|really)( |$))+",
        filler: "((um|umm|uh|uhm|er|erm|hmm|hm|mm|ah|oh|well|like|so)( |$))+",
        stop: "stop|wait|hold on|hang on|be quiet|shut up|never mind|pause",
        stopTail: " (it|talking|please|now|there|a|one|second|sec|minute|moment)",
        // Two or three odd words are more often the app's own voice, misheard, than a person.
        interruptionLength: 4)

    private static let chinese = Words(
        hanging: [
            "然后", "但是", "可是", "不过", "因为", "所以", "还有", "就是", "那个", "这个", "如果", "的话", "和", "跟", "嗯", "呃", "把", "在", "比如",
        ],
        closing: ["吗", "呢", "吧", "了", "谢谢", "一下", "好", "好的", "可以", "是的", "不是", "不用"],
        backchannel: "(嗯|嗯嗯|对|对对|是|是的|好|好的|哦|噢|啊|行|明白|明白了|知道了|原来如此|这样啊|没错)+",
        filler: "(呃|额|啊|哦|唔|那个)+",
        stop: "停(一下|下|止|$)|等一下|等等|稍等|别说了|不要说了|安静|够了", stopTail: "吧|一下|来|了",
        interruptionLength: 3)
}
