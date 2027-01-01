import Foundation

/// Cuts a reply that is still being written into pieces that can be spoken right away.
/// Feed it the whole text so far; it returns only what is new and complete.
public struct SentenceChunker {
    /// The first piece may end at a comma, so that speech starts sooner.
    private let firstPieceMinimum: Int
    private let language: Language
    private var consumed = 0
    private var hasSpoken = false

    public init(_ language: Language) {
        self.language = language
        firstPieceMinimum = language.hasSpaces ? 20 : 8
    }

    public mutating func feed(_ text: String, isComplete: Bool) -> [String] {
        let chars = Array(text)
        guard chars.count > consumed else { return [] }
        var pieces: [String] = []
        var start = consumed
        var i = start
        while i < chars.count {
            if isFence(chars, at: i) {
                guard let end = fenceEnd(chars, from: i) else {
                    if isComplete { i = chars.count }
                    break
                }
                i = end
                append(chars[start..<i], to: &pieces)
                start = i
                continue
            }
            if isBoundary(chars, at: i, isComplete: isComplete, pieceStart: start) {
                var end = i + 1
                while end < chars.count, "。！？!?」』）)".contains(chars[end]) { end += 1 }
                // A closing bracket may still be on its way.
                append(chars[start..<end], to: &pieces)
                start = end
                i = end
                continue
            }
            i += 1
        }
        if isComplete, start < chars.count {
            append(chars[start...], to: &pieces)
            start = chars.count
        }
        consumed = start
        return pieces
    }

    private mutating func append(_ slice: ArraySlice<Character>, to pieces: inout [String]) {
        let spoken = SpokenText.clean(String(slice), language)
        guard spoken.contains(where: { $0.isLetter || $0.isNumber }) else { return }
        pieces.append(spoken)
        hasSpoken = true
    }

    private func isBoundary(_ c: [Character], at i: Int, isComplete: Bool, pieceStart: Int) -> Bool {
        switch c[i] {
        case "。", "！", "？", "\n":
            return !insideTable(c, pieceStart: pieceStart, at: i)
        case ".", "!", "?":
            return i + 1 < c.count && c[i + 1].isWhitespace && !(i > 0 && c[i - 1].isNumber)
        case ",":
            return !hasSpoken && i + 1 < c.count && c[i + 1].isWhitespace && i - pieceStart + 1 >= firstPieceMinimum
        case "、", "，":
            return !hasSpoken && i - pieceStart + 1 >= firstPieceMinimum
        default:
            return false
        }
    }

    /// Keeps the rows of a table together, so that it is announced once.
    private func insideTable(_ c: [Character], pieceStart: Int, at i: Int) -> Bool {
        var lineStart = i
        while lineStart > pieceStart, c[lineStart - 1] != "\n" { lineStart -= 1 }
        guard lineStart < c.count, c[lineStart] == "|" else { return false }
        guard c[i] == "\n" else { return true }
        return i + 1 >= c.count || c[i + 1] == "|"
    }

    private func isFence(_ c: [Character], at i: Int) -> Bool {
        (i == 0 || c[i - 1] == "\n") && i + 2 < c.count && c[i] == "`" && c[i + 1] == "`" && c[i + 2] == "`"
    }

    private func fenceEnd(_ c: [Character], from i: Int) -> Int? {
        var j = i + 3
        while j < c.count {
            if c[j - 1] == "\n", isFence(c, at: j) {
                var end = j + 3
                while end < c.count, c[end] != "\n" { end += 1 }
                return end
            }
            j += 1
        }
        return nil
    }
}
