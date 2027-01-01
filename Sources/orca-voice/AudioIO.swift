import AVFoundation
import OrcaVoiceCore

/// One audio engine for both directions, so macOS can subtract the app's own voice from the
/// microphone. That is what makes it possible to interrupt without headphones.
@MainActor
final class AudioIO {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let outputFormat = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)!
    private var onInput: (@Sendable (AVAudioPCMBuffer) -> Void)?
    private var observer: NSObjectProtocol?

    /// Called when the sound could not be brought back after a device change.
    var onFailure: ((any Error) -> Void)?

    /// Without `onInput` only playback runs and the microphone stays off.
    func start(muted: Bool = false, onInput: (@Sendable (AVAudioPCMBuffer) -> Void)?) throws {
        try prepare(muted: muted, onInput: onInput)
        try run()
        // Plugging in headphones stops the engine; bring it back on the new device.
        observer = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.restart() }
        }
    }

    /// Everything short of switching the microphone on.
    func prepare(muted: Bool, onInput: (@Sendable (AVAudioPCMBuffer) -> Void)?) throws {
        self.onInput = onInput
        engine.attach(player)
        if onInput != nil {
            try engine.inputNode.setVoiceProcessingEnabled(true)
            engine.inputNode.voiceProcessingOtherAudioDuckingConfiguration = .init(
                enableAdvancedDucking: false, duckingLevel: .min)
        }
        engine.connect(player, to: engine.mainMixerNode, format: outputFormat)
        engine.mainMixerNode.outputVolume = muted ? 0 : 1
        wire()
    }

    private func wire() {
        if let onInput {
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            // Voice processing refuses to start (-10875) unless both directions run at the same rate,
            // and the engine's default for the output is 44.1 kHz whatever the microphone uses.
            engine.connect(
                engine.mainMixerNode, to: engine.outputNode,
                format: AVAudioFormat(standardFormatWithSampleRate: format.sampleRate, channels: 1))
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 2048, format: format, block: Self.tap(onInput))
        }
        engine.prepare()
    }

    private func run() throws {
        try engine.start()
        player.play()
    }

    private func restart() {
        guard !engine.isRunning else { return }
        do {
            wire()
            try run()
        } catch {
            onFailure?(error)
        }
    }

    /// Built outside the main actor: the audio thread calls it.
    nonisolated private static func tap(_ handler: @escaping @Sendable (AVAudioPCMBuffer) -> Void) -> AVAudioNodeTapBlock {
        { buffer, _ in if let mono = buffer.firstChannel() { handler(mono) } }
    }

    func stop() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        player.stop()
        if onInput != nil { engine.inputNode.removeTap(onBus: 0) }
        engine.stop()
        engine.detach(player)
        onInput = nil
    }

    /// Returns when the sound has been heard, or at once after `stopPlayback`.
    func play(_ buffer: AVAudioPCMBuffer) async {
        guard engine.isRunning, let ready = try? buffer.converted(to: outputFormat) else { return }
        if !player.isPlaying { player.play() }
        await player.scheduleBuffer(ready, at: nil, options: [], completionCallbackType: .dataPlayedBack)
    }

    func stopPlayback() {
        player.stop()
        if engine.isRunning { player.play() }
    }
}

extension AVAudioPCMBuffer {
    /// Voice processing delivers several channels; the first one is the cleaned voice.
    func firstChannel() -> AVAudioPCMBuffer? {
        guard let source = floatChannelData, frameLength > 0,
              let format = AVAudioFormat(standardFormatWithSampleRate: format.sampleRate, channels: 1),
              let copy = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameLength) else { return nil }
        copy.frameLength = frameLength
        let step = stride
        for i in 0..<Int(frameLength) { copy.floatChannelData![0][i] = source[0][i * step] }
        return copy
    }

    func converted(to target: AVAudioFormat) throws -> AVAudioPCMBuffer {
        if format == target { return self }
        guard let converter = AVAudioConverter(from: format, to: target) else { throw AudioError.format }
        return try converted(with: converter)
    }

    /// Reuse one converter for a live stream, so the joins between buffers stay clean.
    func converted(with converter: AVAudioConverter, endOfStream: Bool = true) throws -> AVAudioPCMBuffer {
        let target = converter.outputFormat
        let capacity = AVAudioFrameCount(Double(frameLength) * target.sampleRate / format.sampleRate) + 1024
        guard let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { throw AudioError.format }
        var given = false
        var failure: NSError?
        converter.convert(to: out, error: &failure) { _, status in
            if given {
                status.pointee = endOfStream ? .endOfStream : .noDataNow
                return nil
            }
            given = true
            status.pointee = .haveData
            return self
        }
        if let failure { throw failure }
        return out
    }

    var loudness: Float {
        guard let data = floatChannelData, frameLength > 0 else { return 0 }
        var sum: Float = 0
        for i in 0..<Int(frameLength) { sum += data[0][i] * data[0][i] }
        return (sum / Float(frameLength)).squareRoot()
    }
}

enum AudioError: LocalizedError {
    case format
    var errorDescription: String? { 
        Display.text("音声の形式を変換できませんでした。", "Could not convert the audio format.", "无法转换音频格式。")
    }
}
