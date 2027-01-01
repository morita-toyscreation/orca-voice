import Foundation

/// Turns an agent's Markdown into words that sound natural when read aloud.
public enum SpokenText {
    public static func clean(_ markdown: String, _ language: Language) -> String {
        var out: [String] = []
        var inFence = false
        var inTable = false
        for rawLine in markdown.components(separatedBy: "\n") {
            var line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("```") || line.hasPrefix("~~~") {
                if !inFence { out.append(language.codeNotice) }
                inFence.toggle()
                continue
            }
            if inFence { continue }
            if line.hasPrefix("|") {
                if !inTable { out.append(language.tableNotice) }
                inTable = true
                continue
            }
            inTable = false
            if line.range(of: #"^([-*_]\s*){3,}$"#, options: .regularExpression) != nil { continue }
            line = line.replacing(#"^(#{1,6}|>+)\s+"#, "")
            line = line.replacing(#"^([-*+•・]|\d+[.)])\s+"#, "")
            line = inline(line, language)
            if !line.isEmpty { out.append(line) }
        }
        return out.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func inline(_ line: String, _ language: Language) -> String {
        line
            .replacing(#"!\[([^\]]*)\]\([^)]*\)"#, "$1")
            .replacing(#"\[([^\]]+)\]\([^)]*\)"#, "$1")
            .replacing(#"https?://[^\s、。）)]+"#, language.link)
            .replacing(#"\*\*|__|~~|`"#, "")
            .replacing(#"(?<![\w*])\*(?=\S)|(?<=\S)\*(?![\w*])"#, "")
            // Say "main.swift", not every folder that leads to it.
            .replacing(#"(?<![\w.])[~.]?(?:/?[\w.@-]+)?(?:/[\w.@-]+)*/([\w@-]+\.[A-Za-z]\w*)"#, "$1")
            .replacing(#"[\x{1F300}-\x{1FAFF}\x{2600}-\x{27BF}\x{FE0F}\x{200D}]"#, "")
            .replacing(#"\s{2,}"#, " ")
            .trimmingCharacters(in: .whitespaces)
    }
}

extension String {
    func replacing(_ pattern: String, _ template: String) -> String {
        replacingOccurrences(of: pattern, with: template, options: .regularExpression)
    }
}
