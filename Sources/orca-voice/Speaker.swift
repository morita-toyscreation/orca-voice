import AVFoundation
import CryptoKit
import OrcaVoiceCore

/// Speaks pieces in order. The next pieces are synthesized while the current one plays.
@MainActor
final class Speaker {
    private struct Item { var text: String; var sound: Task<AVAudioPCMBuffer, any Error> }

    private let audio: AudioIO
    private let voice: any Voice
    private let cache: URL
    private var queue: [Item] = []
    private var playing: Task<Void, Never>?
    private var lastSynthesis: Task<AVAudioPCMBuffer, any Error>?
    private var prepared: [String: AVAudioPCMBuffer] = [:]
    private(set) var recent: [String] = []
    private(set) var lastSpokeAt = Date.distantPast
    var onSpeak: ((String) -> Void)?
    var onError: ((any Error) -> Void)?

    init(audio: AudioIO, voiceID: String, language: Language) {
        self.audio = audio
        voice = Voices.make(voiceID, language)
        cache = URL.cachesDirectory.appending(path: "orca-voice").appending(path: Self.fileName(voiceID))
    }

    /// True from the first sound to the last, pauses between sentences included.
    private(set) var isAudible = false
    var isBusy: Bool { playing != nil }
    /// What the microphone might be picking up from the loudspeaker.
    var recentText: String { recent.joined(separator: " ") }

    /// Keeps short phrases ready, on disk too, so they can be said without any delay.
    func prepare(_ phrases: [String]) async {
        try? FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        for phrase in phrases where prepared[phrase] == nil {
            let file = cache.appending(path: Self.fileName(phrase) + ".caf")
            if let saved = try? AVAudioFile(forReading: file).wholeBuffer() {
                prepared[phrase] = saved
                continue
            }
            // A slow engine should work on the answer first.
            while isBusy, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(300)) }
            if Task.isCancelled { return }
            guard let sound = try? await voice.synthesize(phrase) else { continue }
            prepared[phrase] = sound
            try? AVAudioFile(forWriting: file, settings: sound.format.settings).write(from: sound)
        }
    }

    private static func fileName(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
    }

    func isPrepared(_ phrase: String) -> Bool { prepared[phrase] != nil }

    func say(_ text: String) {
        let sound: Task<AVAudioPCMBuffer, any Error>
        if let ready = prepared[text] {
            sound = Task { ready }
        } else {
            let previous = lastSynthesis, voice = voice
            sound = Task {
                _ = try? await previous?.value
                try Task.checkCancellation()
                return try await voice.synthesize(text)
            }
            lastSynthesis = sound
        }
        queue.append(Item(text: text, sound: sound))
        if playing == nil { playing = Task { await drain() } }
    }

    func stop() {
        playing?.cancel()
        playing = nil
        queue.forEach { $0.sound.cancel() }
        queue = []
        lastSynthesis = nil
        if isAudible { lastSpokeAt = Date() }
        isAudible = false
        audio.stopPlayback()
    }

    private func drain() async {
        while !Task.isCancelled, let item = queue.first {
            do {
                let sound = try await item.sound.value
                if Task.isCancelled { return }
                recent = (recent + [item.text]).suffix(3)
                isAudible = true
                onSpeak?(item.text)
                await audio.play(sound)
                if Task.isCancelled { return }
                lastSpokeAt = Date()
            } catch {
                if Task.isCancelled { return }
                onError?(error)
            }
            queue.removeFirst()
        }
        guard !Task.isCancelled else { return }
        isAudible = false
        playing = nil
    }
}
