import AVFoundation
import Observation
import OrcaVoiceCore

/// Listens, sends, follows the reply and speaks it, until it is told to stop.
@MainActor @Observable
final class Conversation {
    enum Phase {
        case off, starting, listening, thinking, speaking

        var name: String {
            switch self {
            case .off: Display.text("停止中", "Off", "已停止")
            case .starting: Display.text("準備中", "Getting ready", "准备中")
            case .listening: Display.text("聞いています", "Listening", "正在聆听")
            case .thinking: Display.text("考えています", "Thinking", "正在思考")
            case .speaking: Display.text("話しています", "Speaking", "正在说话")
            }
        }
    }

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
    /// The words being heard began while the app was speaking, so they may be its own voice.
    @ObservationIgnored private var mayBeOwnVoice = false

    init(orca: OrcaClient = OrcaClient()) { self.orca = orca }

    /// `simulated` runs without a microphone or sound; the caller feeds audio through the result.
    @discardableResult
    func start(session: String, language: Language, voice: String, simulated: Bool = false) async -> (@Sendable (AVAudioPCMBuffer) -> Void)? {
        await stop()
        phase = .starting
        clear()
        self.session = session
        self.language = language
        turns = TurnTaking(language)
        do {
            if !simulated, await !AVCaptureDevice.requestAccess(for: .audio) {
                throw OrcaError(message: Display.text(
                    "マイクが許可されていません。システム設定の「プライバシーとセキュリティ」→「マイク」で Orca Voice をオンにしてください。",
                    "Microphone access is off. Turn on Orca Voice in System Settings → Privacy & Security → Microphone.",
                    "没有麦克风权限。请在系统设置的“隐私与安全性”→“麦克风”中打开 Orca Voice。"))
            }
            let audio = AudioIO(), listener = Listener()
            self.audio = audio
            self.listener = listener
            try await listener.start(locale: Locale(identifier: language.localeID)) { [weak self] in
                self?.notice = Display.text(
                    "\(language.name)の聞き取りに使うデータを、macOS が取り込んでいます。初回だけ時間がかかります。",
                    "macOS is downloading the speech recognition data for \(language.name). This happens only the first time.",
                    "macOS 正在下载\(language.name)的语音识别数据，仅第一次需要等待。")
            }
            notice = nil
            audio.onFailure = { [weak self] _ in
                self?.problem = Display.text(
                    "マイクかスピーカーの切り替えに失敗しました。会話を一度止めて、始め直してください。",
                    "Could not switch the microphone or the output. End the conversation and start it again.",
                    "无法切换麦克风或输出设备。请结束对话后重新开始。")
            }
            do {
                try audio.start(muted: simulated, onInput: simulated ? nil : listener.input)
            } catch {
                throw OrcaError(message: Display.text(
                    "マイクとスピーカーを準備できませんでした。ほかの通話アプリを閉じるか、イヤホンをつなぎ直して、もう一度試してください。",
                    "Could not get the microphone and the output ready. Close other calling apps or reconnect your headphones, then try again.",
                    "无法准备好麦克风和输出设备。请关闭其他通话应用，或重新连接耳机后再试一次。") + " (\((error as NSError).code))")
            }
            let speaker = Speaker(audio: audio, voiceID: voice, language: language)
            speaker.onSpeak = { [weak self] in self?.onEvent?("speak \($0)") }
            speaker.onError = { [weak self] in self?.problem = Display.text("読み上げに失敗しました: ", "Could not speak: ", "朗读失败：") + $0.localizedDescription }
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

    /// Forgets what the window shows of the last conversation. The chat in Orca keeps it.
    func clear() {
        lastSaid = ""
        reply = ""
        problem = nil
    }

    func stop() async {
        loop?.cancel(); following?.cancel(); preparing?.cancel()
        loop = nil; following = nil; preparing = nil
        speaker?.stop()
        audio?.stop()
        await listener?.stop()
        speaker = nil; audio = nil; listener = nil
        turnIsOpen = false
        mayBeOwnVoice = false
        heard = ""
        notice = nil
        phase = .off
    }

    private func tick() async {
        guard let listener, let speaker else { return }
        let text = listener.heard
        heard = text
        if text.isEmpty { mayBeOwnVoice = false }

        if speaker.isAudible {
            phase = .speaking
            if turns.isInterruption(text, whileSaying: speaker.recentText) {
                onEvent?("interrupted by \(text)")
                speaker.stop()
                isHushed = true
                mayBeOwnVoice = false
                return
            }
            mayBeOwnVoice = !text.isEmpty
            if !text.isEmpty, listener.quietFor > 1.2 {
                _ = await listener.take()
            }
            return
        }

        phase = turnIsOpen ? .thinking : .listening
        guard !text.isEmpty else { return }
        phase = .listening
        guard listener.quietFor >= turns.silenceNeeded(after: text) else { return }
        let wasOwnVoice = mayBeOwnVoice
        let said = await listener.take()
        guard !Task.isCancelled, !turns.isFillerOnly(said) else { return }
        if wasOwnVoice, !turns.isInterruption(said, whileSaying: speaker.recentText) { return }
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
