import Foundation

public struct OrcaAgent: Decodable, Identifiable, Hashable, Sendable {
    public var orcaSessionId: String?
    public var kind: String
    public var agent: String?
    public var state: String
    public var workspace: String
    public var worktreeId: String?
    public var title: String?

    public var id: String { orcaSessionId ?? "" }
    public var label: String { "\(workspace) — \(title ?? agent ?? "chat")" }
}

public struct Conversation: Decodable, Sendable {
    public var entries: [ConversationEntry]
    public var state: String?
}

public struct OrcaError: LocalizedError {
    public var message: String
    public init(message: String) { self.message = message }
    public var errorDescription: String? { message }
}

/// Talks to Orca only through its public `orca` command, so it survives Orca updates.
public struct OrcaClient: Sendable {
    public var executable: String

    public init(executable: String? = nil) {
        let candidates = [
            ProcessInfo.processInfo.environment["ORCA_CLI"], "/usr/local/bin/orca", "/opt/homebrew/bin/orca",
            "/Applications/Orca.app/Contents/Resources/bin/orca",
        ].compactMap { $0 }
        self.executable = executable
            ?? candidates.first(where: FileManager.default.isExecutableFile(atPath:)) ?? "/usr/local/bin/orca"
    }

    /// Chats only: Orca's CLI cannot send a message to an agent that runs in a terminal this way.
    public func chats() async throws -> [OrcaAgent] {
        struct List: Decodable { var agents: [OrcaAgent] }
        let list: List = try await call(["agent", "list"])
        return list.agents.filter { $0.kind == "chat" && $0.orcaSessionId != nil }
    }

    public func read(_ session: String, limit: Int = 100) async throws -> Conversation {
        try await call(["agent", "read", address(session), "--limit", String(limit)])
    }

    /// `steer` joins the turn that is running instead of waiting behind it.
    public func send(_ text: String, to session: String, steer: Bool) async throws {
        struct Accepted: Decodable { var status: String }
        // `--text=` keeps words that begin with a dash from being read as an option.
        let _: Accepted = try await call(
            ["agent", "send", address(session), "--text=" + text] + (steer ? ["--now"] : []))
    }

    /// Shows the chat's workspace in the Orca window. Orca has no public command for a single chat tab.
    public func show(_ chat: OrcaAgent) async throws {
        struct Shown: Decodable { var hostWindow: String? }
        guard let worktree = chat.worktreeId else { return }
        let _: Shown = try await call(["worktree", "activate", "--worktree", "id:" + worktree])
    }

    private func address(_ session: String) -> String { "orca_session_id:" + session }

    private func call<T: Decodable & Sendable>(_ arguments: [String]) async throws -> T {
        let executable = executable
        return try await Task.detached {
            let process = Process(), out = Pipe()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments + ["--json"]
            process.standardOutput = out
            process.standardError = FileHandle.nullDevice
            process.standardInput = FileHandle.nullDevice
            try process.run()
            let data = out.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return try Self.decode(data)
        }.value
    }

    static func decode<T: Decodable>(_ data: Data) throws -> T {
        guard let envelope = try? JSONDecoder().decode(Envelope<T>.self, from: data) else {
            throw OrcaError(message: Display.text(
                "Orca から読み取れる返事がありませんでした。Orca が起動しているか確認してください。",
                "Orca gave no readable answer. Check that Orca is running.",
                "Orca 没有返回可读取的回复。请确认 Orca 正在运行。"))
        }
        guard envelope.ok, let result = envelope.result else {
            throw OrcaError(message: envelope.error?.message ?? Display.text(
                "Orca がこの操作を受け付けませんでした。", "Orca did not accept this action.", "Orca 没有接受这个操作。"))
        }
        return result
    }
}

private struct Failure: Decodable { var message: String? }
private struct Envelope<R: Decodable>: Decodable { var ok: Bool; var result: R?; var error: Failure? }
