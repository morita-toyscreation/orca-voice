import AVFoundation
import OrcaVoiceCore
import Speech

/// Live speech recognition on this Mac. Nothing that is said leaves the computer from here.
@MainActor
final class Listener {
    /// What has been heard since the last `take()`, partial words included.
    private(set) var heard = ""
    private var settled = ""
    private var lastTextChange = Date.distantPast
    /// Sound up to here belongs to an utterance that has already been taken.
    private var taken = CMTime.zero
    private var analyzer: SpeechAnalyzer?
    private var results: Task<Void, Never>?
    private var feed: Feed?

    func start(locale: Locale, onDownload: () -> Void) async throws {
        let transcriber = SpeechTranscriber(
            locale: locale, transcriptionOptions: [], reportingOptions: [.volatileResults, .fastResults],
            attributeOptions: [])
        if let install = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            onDownload()
            try await install.downloadAndInstall()
        }
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
            throw AudioError.format
        }
        let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream()
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        try await analyzer.prepareToAnalyze(in: format)
        try await analyzer.start(inputSequence: stream)
        self.analyzer = analyzer
        feed = Feed(format: format, continuation: continuation)
        results = Task { [weak self] in
            do {
                for try await result in transcriber.results {
                    self?.receive(String(result.text.characters), until: result.range.end, isFinal: result.isFinal)
                }
            } catch {}
        }
    }

    /// Safe to call from the audio thread.
    var input: (@Sendable (AVAudioPCMBuffer) -> Void)? {
        guard let feed else { return nil }
        return { feed.append($0) }
    }

    /// Time since the person last made a sound or the recognizer last changed its mind.
    var quietFor: TimeInterval {
        let sinceText = Date().timeIntervalSince(lastTextChange)
        let sinceVoice = Date().timeIntervalSince(feed?.lastVoice ?? .distantPast)
        // Steady noise such as a fan must not keep the turn open for ever.
        if sinceText > 2.5 { return sinceText }
        // The recognizer runs a little behind the voice: once it has settled, trust the voice.
        return sinceText > 0.4 ? sinceVoice : min(sinceText, sinceVoice)
    }

    /// Ends the utterance and returns it with the recognizer's final wording.
    func take() async -> String {
        let before = heard, end = feed?.fed ?? .zero
        try? await analyzer?.finalize(through: nil)
        // The final wording comes in one piece or several; sending the first alone would cut the sentence short.
        let limit = Date().addingTimeInterval(0.5)
        repeat {
            try? await Task.sleep(for: .milliseconds(30))
        } while !Wording.isWhole(settled, before: before) && Date() < limit && !Task.isCancelled
        defer { heard = ""; settled = ""; taken = end }
        return Wording.best(final: settled, before: before)
    }

    func stop() async {
        feed?.finish()
        await analyzer?.cancelAndFinishNow()
        results?.cancel()
        analyzer = nil; feed = nil; results = nil
        heard = ""; settled = ""; taken = .zero
    }

    private func receive(_ text: String, until end: CMTime, isFinal: Bool) {
        guard end > taken else { return }
        let before = heard
        if isFinal { settled += text }
        heard = isFinal ? settled : settled + text
        if heard != before { lastTextChange = Date() }
    }
}

/// Converts microphone audio for the recognizer and notes when there was a voice in it.
private final class Feed: @unchecked Sendable {
    private let lock = NSLock()
    private let format: AVAudioFormat
    private let continuation: AsyncStream<AnalyzerInput>.Continuation
    private var converter: AVAudioConverter?
    private var noise: Float = 0.003
    private var voiceAt = Date.distantPast
    private var frames: AVAudioFramePosition = 0

    init(format: AVAudioFormat, continuation: AsyncStream<AnalyzerInput>.Continuation) {
        self.format = format
        self.continuation = continuation
    }

    var lastVoice: Date { lock.withLock { voiceAt } }

    /// How much sound the recognizer has been given.
    var fed: CMTime { lock.withLock { CMTime(value: frames, timescale: CMTimeScale(format.sampleRate)) } }

    func append(_ buffer: AVAudioPCMBuffer) {
        lock.withLock {
            let level = buffer.loudness
            if level > max(noise * 3, 0.006) { voiceAt = Date() }
            noise += (level - noise) * (level < noise ? 0.2 : 0.005)
            if converter?.inputFormat != buffer.format {
                converter = AVAudioConverter(from: buffer.format, to: format)
            }
            guard let converter, let ready = try? buffer.converted(with: converter, endOfStream: false),
                  ready.frameLength > 0 else { return }
            frames += AVAudioFramePosition(ready.frameLength)
            continuation.yield(AnalyzerInput(buffer: ready))
        }
    }

    func finish() { continuation.finish() }
}
