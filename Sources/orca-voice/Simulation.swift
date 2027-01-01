import AVFoundation
import OrcaVoiceCore

/// Runs a whole conversation from audio files: no microphone, no sound, real Orca chat.
@MainActor
enum Simulation {
    static func run(files: [String], session: String, language: Language, voice: String) async -> Int32 {
        let conversation = Conversation()
        let began = Date()
        conversation.onEvent = { print(String(format: "%6.2f  %@", Date().timeIntervalSince(began), $0)) }
        guard let feed = await conversation.start(session: session, language: language, voice: voice, simulated: true) else {
            print("error: \(conversation.problem ?? "could not start")")
            return 1
        }
        // Each later file is spoken over the reply to the one before it.
        for (index, file) in files.enumerated() {
            if index > 0 {
                await wait(upTo: 30) { conversation.isAudible }
                await play(nil, seconds: 1, into: feed)
            }
            do {
                let sound = try AVAudioFile(forReading: URL(fileURLWithPath: file)).wholeBuffer()
                print(String(format: "%6.2f  play %@", Date().timeIntervalSince(began), (file as NSString).lastPathComponent))
                await play(sound, seconds: 0, into: feed)
                print(String(format: "%6.2f  end of speech", Date().timeIntervalSince(began)))
            } catch {
                print("error: \(error.localizedDescription)")
                return 1
            }
            if index == files.count - 1 {
                let quiet = Task { await play(nil, seconds: 60, into: feed) }
                try? await Task.sleep(for: .seconds(3))
                await wait(upTo: 50) { conversation.isSettled }
                quiet.cancel()
            } else {
                await play(nil, seconds: 2.5, into: feed)
            }
        }
        let settled = conversation.isSettled
        print("reply: \(conversation.reply)")
        await conversation.stop()
        return settled ? 0 : 1
    }

    private static func wait(upTo seconds: Double, until done: () -> Bool) async {
        let end = Date().addingTimeInterval(seconds)
        while !done(), Date() < end { try? await Task.sleep(for: .milliseconds(50)) }
    }

    /// Feeds sound, or silence, at the speed a microphone would.
    private static func play(_ sound: AVAudioPCMBuffer?, seconds: Double, into feed: @Sendable (AVAudioPCMBuffer) -> Void) async {
        let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)!
        let source = try? sound?.converted(to: format)
        let total = source.map { Int($0.frameLength) } ?? Int(seconds * 48_000)
        let step = 4_800
        var next = ContinuousClock.now
        for start in Swift.stride(from: 0, to: total, by: step) where !Task.isCancelled {
            let piece = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(step))!
            piece.frameLength = AVAudioFrameCount(step)
            for i in 0..<step {
                let at = start + i
                piece.floatChannelData![0][i] = source.flatMap { at < Int($0.frameLength) ? $0.floatChannelData![0][at] : nil } ?? 0
            }
            feed(piece)
            next += .milliseconds(100)
            try? await Task.sleep(until: next, clock: .continuous)
        }
    }
}
