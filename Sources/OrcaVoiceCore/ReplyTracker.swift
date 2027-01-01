import Foundation

public struct ConversationEntry: Decodable, Equatable, Sendable {
    public var kind: String
    public var role: String?
    public var text: String?
    public var pending: Bool?

    public init(kind: String, role: String? = nil, text: String? = nil, pending: Bool? = nil) {
        self.kind = kind; self.role = role; self.text = text; self.pending = pending
    }
}

/// Follows the agent's answer to one message through repeated reads of the conversation.
public struct ReplyTracker {
    public struct Update: Equatable {
        public var speak: [String] = []
        public var fullText = ""
        /// A question or a permission request that waits for the person.
        public var waitingFor: String?
        public var finished = false
    }

    private let sent: String
    private var messageIndex = 0
    private let language: Language
    private var chunker: SentenceChunker
    private var announced: Set<String> = []

    public init(sent: String, language: Language) {
        self.sent = sent
        self.language = language
        chunker = SentenceChunker(language)
    }

    public mutating func read(_ entries: [ConversationEntry], state: String?) -> Update {
        var update = Update()
        guard let marker = entries.lastIndex(where: { $0.role == "user" && same($0.text, sent) }) else {
            return update
        }
        let after = entries[(marker + 1)...]
        let working = state == "working"
        let messages = after.enumerated().filter {
            $0.element.kind == "message" && $0.element.role == "assistant" && !($0.element.text ?? "").isEmpty
        }
        update.fullText = messages.map { $0.element.text ?? "" }.joined(separator: "\n\n")

        while messageIndex < messages.count {
            let message = messages[messageIndex]
            let isLastEntry = message.offset == after.count - 1
            let complete = !working || !isLastEntry
            update.speak += chunker.feed(message.element.text ?? "", isComplete: complete)
            guard complete else { break }
            messageIndex += 1
            chunker = SentenceChunker(language)
        }

        if let wait = after.last(where: { $0.pending == true }) {
            let text = wait.text ?? ""
            if announced.insert(wait.kind + text).inserted { update.waitingFor = text }
        } else if !working, let error = after.last, error.kind == "error" {
            if announced.insert("error" + (error.text ?? "")).inserted {
                update.speak.append(language.stoppedWithError)
            }
            update.finished = true
        } else if !working, !messages.isEmpty {
            update.finished = true
        }
        return update
    }

    private func same(_ a: String?, _ b: String) -> Bool {
        a?.trimmingCharacters(in: .whitespacesAndNewlines) == b.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
