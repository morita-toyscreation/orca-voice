import AVFoundation
import Observation
import OrcaVoiceCore

/// Listens, sends, follows the reply and speaks it, until it is told to stop.
@MainActor @Observable
final class Conversation {
    enum Phase: String { case off = "停止中", starting = "準備中", listening = "聞いています", thinking = "考えています", speaking = "話しています" }

    private(set) var phase = Phase.off
    private(set) var heard = ""
    private(set) var lastSaid = ""
    private(set) var reply = ""
    private(set) var problem: String?
    /// Something that takes a while, such as the first use of a language.
    private(set) var notice: String?

    @ObservationIgnored var onEvent: ((String) -> Void)?
    @ObservationIgnored private let orca: OrcaClient
    @ObservationIgnored private var session = ""
    @ObservationIgnored private var language = Language.japanese
    @ObservationIgnored private var turns = TurnTaking(.japanese)
    @ObservationIgnored private var introduced: Set<String> = []
    @ObservationIgnored private var audio: AudioIO?
    @ObservationIgnored private var listener: Listener?
    @ObservationIgnored private var speaker: Speaker?
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var following: Task<Void, Never>?
    @ObservationIgnored private var preparing: Task<Void, Never>?
    @ObservationIgnored private var turnIsOpen = false
    /// Set when the person cuts an answer short: it is still followed to its end, but not spoken.
    @ObservationIgnored private var isHushed = false

    init(orca: OrcaClient = OrcaClient()) { self.orca = orca }

    /// `simulated` runs without a microphone or sound; the caller feeds audio through the result.
    @discardableResult
    func start(session: String, language: Language, voice: String, simulated: Bool = false) async -> (@Sendable (AVAudioPCMBuffer) -> Void)? {
        await stop()
        phase = .starting
        problem = nil
        self.session = session
        self.language = language
        turns = TurnTaking(language)
        do {
            if !simulated, await !AVCaptureDevice.requestAccess(for: .audio) {
                throw OrcaError(message: "マイクが許可されていません。システム設定の「プライバシーとセキュリティ」→「マイク」で Orca Voice をオンにしてください。")
            }
            let audio = AudioIO(), listener = Listener()
            self.audio = audio
            self.listener = listener
            try await listener.start(locale: Locale(identifier: language.localeID)) { [weak self] in
                self?.notice = "\(language.name)の聞き取りに使うデータを、macOS が取り込んでいます。初回だけ時間がかかります。"
            }
            notice = nil
            audio.onFailure = { [weak self] _ in
                self?.problem = "マイクかスピーカーの切り替えに失敗しました。会話を一度止めて、始め直してください。"
            }
            do {
                try audio.start(muted: simulated, onInput: simulated ? nil : listener.input)
            } catch {
                throw OrcaError(message: "マイクとスピーカーを準備できませんでした。ほかの通話アプリを閉じるか、イヤホンをつなぎ直して、もう一度試してください。（\((error as NSError).code)）")
            }
            let speaker = Speaker(audio: audio, voiceID: voice, language: language)
            speaker.onSpeak = { [weak self] in self?.onEvent?("speak \($0)") }
            speaker.onError = { [weak self] in self?.problem = "読み上げに失敗しました: \($0.localizedDescription)" }
            self.speaker = speaker
            preparing = Task { await speaker.prepare(language.acknowledgements + language.stillWorking) }
            loop = Task { [weak self] in
                while !Task.isCancelled {
                    await self?.tick()
                    try? await Task.sleep(for: .milliseconds(50))
                }
            }
            phase = .listening
            onEvent?("ready")
            return listener.input
        } catch {
            await stop()
            problem = error.localizedDescription
            return nil
        }
    }

    func stop() async {
        loop?.cancel(); following?.cancel(); preparing?.cancel()
        loop = nil; following = nil; preparing = nil
        speaker?.stop()
        audio?.stop()
        await listener?.stop()
        speaker = nil; audio = nil; listener = nil
        turnIsOpen = false
        heard = ""
        notice = nil
        phase = .off
    }

    private func tick() async {
        guard let listener, let speaker else { return }
        let text = listener.heard
        heard = text

        if speaker.isAudible {
            phase = .speaking
            if turns.isInterruption(text, whileSaying: speaker.recentText) {
                onEvent?("interrupted by \(text)")
                speaker.stop()
                isHushed = true
            } else if !text.isEmpty, listener.quietFor > 1.2 {
                _ = await listener.take()
            }
            return
        }

        phase = turnIsOpen ? .thinking : .listening
        guard !text.isEmpty else { return }
        phase = .listening
        guard listener.quietFor >= turns.silenceNeeded(after: text) else { return }
        let said = await listener.take()
        guard !Task.isCancelled, !turns.isFillerOnly(said) else { return }
        let justSpoke = Date().timeIntervalSince(speaker.lastSpokeAt) < 3
        if justSpoke, turns.isEcho(said, of: speaker.recentText) { return }
        if turnIsOpen, turns.isBackchannel(said) { return }
        speaker.stop()
        if turns.isStopOnly(said) {
            onEvent?("quiet")
            isHushed = true
            return
        }
        submit(said)
    }

    private func submit(_ text: String) {
        lastSaid = text
        reply = ""
        problem = nil
        onEvent?("send \(text)")
        following?.cancel()
        let steer = turnIsOpen
        turnIsOpen = true
        isHushed = false
        let message = introduced.contains(session + language.id) ? text : language.introduction + text
        following = Task { [weak self] in await self?.follow(message, steer: steer) }
    }

    private func follow(_ message: String, steer: Bool) async {
        guard let speaker else { return }
        let session = session, language = language
        do {
            try await orca.send(message, to: session, steer: steer)
            introduced.insert(session + language.id)
        } catch {
            guard !Task.isCancelled else { return }
            turnIsOpen = false
            problem = error.localizedDescription
            speaker.say(language.couldNotSend)
            return
        }
        let sentAt = Date()
        var tracker = ReplyTracker(sent: message, language: language)
        var heardAnything = false, acknowledged = false
        var nextProgress = sentAt.addingTimeInterval(20), progressCount = 0, failures = 0

        while !Task.isCancelled {
            do {
                let conversation = try await orca.read(session)
                if Task.isCancelled { return }
                failures = 0
                let update = tracker.read(conversation.entries, state: conversation.state)
                if !update.fullText.isEmpty { reply = update.fullText }
                for piece in update.speak {
                    if !heardAnything { onEvent?("first text") }
                    heardAnything = true
                    if !isHushed { speaker.say(piece) }
                }
                if let question = update.waitingFor {
                    heardAnything = true
                    let spoken = SpokenText.clean(question, language).prefix(language == .english ? 160 : 80)
                    speaker.say(language.waiting(for: String(spoken)))
                }
                if update.finished {
                    turnIsOpen = false
                    onEvent?("finished")
                    return
                }
            } catch {
                failures += 1
                if failures > 10 {
                    guard !Task.isCancelled else { return }
                    turnIsOpen = false
                    problem = error.localizedDescription
                    return
                }
            }

            let now = Date(), personIsTalking = listener?.heard.isEmpty == false
            if !isHushed, !heardAnything, !acknowledged, now.timeIntervalSince(sentAt) > 0.5 {
                acknowledged = true
                let phrase = language.acknowledgements.randomElement()!
                if speaker.isPrepared(phrase), !personIsTalking { speaker.say(phrase) }
            }
            if speaker.isBusy { nextProgress = max(nextProgress, now.addingTimeInterval(20)) }
            if !isHushed, now > nextProgress, !personIsTalking {
                speaker.say(language.stillWorking[progressCount % language.stillWorking.count])
                progressCount += 1
                nextProgress = now.addingTimeInterval(progressCount > 1 ? 120 : 60)
            }
            try? await Task.sleep(for: .milliseconds(200))
        }
    }

    var isSettled: Bool { !turnIsOpen && speaker?.isBusy != true && heard.isEmpty }
    var isAudible: Bool { speaker?.isAudible == true }
    func chats() async throws -> [OrcaAgent] { try await orca.chats() }
    func show(_ chat: OrcaAgent) async throws { try await orca.show(chat) }
}
