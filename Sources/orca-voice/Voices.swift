import AVFoundation
import OrcaVoiceCore

struct VoiceOption: Identifiable, Hashable, Sendable {
    /// `voicevox:<style>` or `system:<identifier>`; saved in the settings.
    var id: String
    var name: String
}

protocol Voice: Sendable {
    func synthesize(_ text: String) async throws -> AVAudioPCMBuffer
}

enum Voices {
    static func options(_ language: Language) async -> [VoiceOption] {
        // VOICEVOX speaks Japanese only.
        (language == .japanese ? await VoicevoxVoice.options() : []) + SystemVoice.options(language)
    }

    static func preferred(_ options: [VoiceOption]) -> VoiceOption? {
        options.first { $0.id == "voicevox:8" } ?? options.first
    }

    static func make(_ id: String, _ language: Language) -> any Voice {
        let parts = id.split(separator: ":", maxSplits: 1).map(String.init)
        if parts.first == "voicevox", let style = parts.last.flatMap(Int.init) { return VoicevoxVoice(style: style) }
        return SystemVoice(identifier: parts.last ?? "", language: language)
    }
}

/// The VOICEVOX app, which answers on this Mac while it is open.
struct VoicevoxVoice: Voice {
    static let base = URL(string: ProcessInfo.processInfo.environment["VOICEVOX_URL"] ?? "http://127.0.0.1:50021")!
    var style: Int

    static func options() async -> [VoiceOption] {
        struct Speaker: Decodable { var name: String; var styles: [Style] }
        struct Style: Decodable { var name: String; var id: Int; var type: String? }
        var request = URLRequest(url: base.appending(path: "speakers"))
        request.timeoutInterval = 2
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let speakers = try? JSONDecoder().decode([Speaker].self, from: data) else { return [] }
        return speakers.flatMap { speaker in
            speaker.styles.filter { ($0.type ?? "talk") == "talk" }.map {
                VoiceOption(id: "voicevox:\($0.id)", name: "VOICEVOX:\(speaker.name)（\($0.name)）")
            }
        }
    }

    func synthesize(_ text: String) async throws -> AVAudioPCMBuffer {
        let queryData = try await post("audio_query", ["text": text], body: nil)
        var query = try JSONSerialization.jsonObject(with: queryData) as? [String: Any] ?? [:]
        // A little faster than reading aloud, and without the silence around each sentence.
        query["speedScale"] = 1.15
        query["intonationScale"] = 1.1
        query["prePhonemeLength"] = 0.03
        query["postPhonemeLength"] = 0.12
        let wav = try await post("synthesis", [:], body: JSONSerialization.data(withJSONObject: query))
        let file = FileManager.default.temporaryDirectory.appending(path: "orca-voice-\(UUID().uuidString).wav")
        try wav.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        return try AVAudioFile(forReading: file).wholeBuffer()
    }

    private func post(_ path: String, _ query: [String: String], body: Data?) async throws -> Data {
        var items = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        items.append(.init(name: "speaker", value: String(style)))
        var request = URLRequest(url: Self.base.appending(path: path).appending(queryItems: items))
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.httpBody = body
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }
}

/// The voices built into macOS. Plainer, but they start at once.
struct SystemVoice: Voice {
    var identifier: String
    var language: Language

    static func options(_ language: Language) -> [VoiceOption] {
        // The downloadable, more natural voices first; then Kyoko, Samantha and Tingting before the robotic ones.
        func rank(_ voice: AVSpeechSynthesisVoice) -> Int {
            voice.quality.rawValue * 2 + (voice.identifier.hasPrefix("com.apple.voice.") ? 1 : 0)
        }
        return AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language == language.localeID && !$0.voiceTraits.contains(.isNoveltyVoice) }
            .sorted { (rank($1), $0.name) < (rank($0), $1.name) }
            .map { voice in
                let quality = switch voice.quality { 
                case .premium: Display.text("（プレミアム）", " (Premium)", "（高级）")
                case .enhanced: Display.text("（拡張）", " (Enhanced)", "（优化音质）")
                default: ""
                }
                return VoiceOption(id: "system:\(voice.identifier)", name: "Mac:\(voice.name)\(quality)")
            }
    }

    func synthesize(_ text: String) async throws -> AVAudioPCMBuffer {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(identifier: identifier) ?? AVSpeechSynthesisVoice(language: language.localeID)
        utterance.rate = language == .japanese ? 0.54 : 0.5
        return try await Recorder().record(utterance)
    }

    private final class Recorder: @unchecked Sendable {
        private let synthesizer = AVSpeechSynthesizer()
        private var parts: [AVAudioPCMBuffer] = []
        private var continuation: CheckedContinuation<AVAudioPCMBuffer, any Error>?

        func record(_ utterance: AVSpeechUtterance) async throws -> AVAudioPCMBuffer {
            try await withCheckedThrowingContinuation { continuation in
                self.continuation = continuation
                synthesizer.write(utterance) { [self] buffer in
                    if let part = buffer as? AVAudioPCMBuffer, part.frameLength > 0 {
                        parts.append(part)
                    } else {
                        self.continuation?.resume(with: Result { try AVAudioPCMBuffer.joined(parts) })
                        self.continuation = nil
                    }
                }
            }
        }
    }
}

extension AVAudioFile {
    func wholeBuffer() throws -> AVAudioPCMBuffer {
        guard let buffer = AVAudioPCMBuffer(pcmFormat: processingFormat, frameCapacity: AVAudioFrameCount(length)) else {
            throw AudioError.format
        }
        try read(into: buffer)
        return buffer
    }
}

extension AVAudioPCMBuffer {
    static func joined(_ parts: [AVAudioPCMBuffer]) throws -> AVAudioPCMBuffer {
        guard let first = parts.first,
              let format = AVAudioFormat(standardFormatWithSampleRate: first.format.sampleRate, channels: 1),
              let whole = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: parts.reduce(0) { $0 + $1.frameLength } + 4096)
        else { throw AudioError.format }
        for part in parts {
            let piece = try part.converted(to: format)
            let at = Int(whole.frameLength), count = Int(piece.frameLength)
            guard at + count <= Int(whole.frameCapacity) else { break }
            memcpy(whole.floatChannelData![0] + at, piece.floatChannelData![0], count * MemoryLayout<Float>.size)
            whole.frameLength += piece.frameLength
        }
        return whole
    }
}
