@preconcurrency import AVFoundation
import os

/// The single AVAudioEngine shared by speech output and speech input.
///
/// Voice processing is enabled on the input node, which gives Apple's echo cancellation.
/// Text to speech and earcons are played through player nodes on this same engine, so the
/// canceller has them as its reference and the mic can still hear the user talking over them
/// (barge-in).
@MainActor
final class AudioEngineHub {
    let engine = AVAudioEngine()
    /// Carries text to speech.
    let speechNode = AVAudioPlayerNode()
    /// Carries earcons, so stopping speech does not cut off a chime.
    let earconNode = AVAudioPlayerNode()
    /// The format every buffer scheduled on the player nodes must use.
    let playbackFormat = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)!

    /// Fan-out of mic buffers to whoever is listening (transcriber, VAD). Thread safe.
    let mic = MicBroadcaster()

    private(set) var isRunning = false
    private var isConfigured = false

    /// The format mic buffers arrive in (valid after `start`).
    var inputFormat: AVAudioFormat { engine.inputNode.outputFormat(forBus: 0) }

    func start(voiceProcessing: Bool) throws {
        guard !isRunning else { return }
        if !isConfigured {
            let input = engine.inputNode
            if voiceProcessing {
                try input.setVoiceProcessingEnabled(true)
                // Keep our own prompts at full volume while the mic is open.
                input.voiceProcessingOtherAudioDuckingConfiguration =
                    AVAudioVoiceProcessingOtherAudioDuckingConfiguration(enableAdvancedDucking: false, duckingLevel: .min)
            }
            engine.attach(speechNode)
            engine.attach(earconNode)
            engine.connect(speechNode, to: engine.mainMixerNode, format: playbackFormat)
            engine.connect(earconNode, to: engine.mainMixerNode, format: playbackFormat)

            let broadcaster = mic
            let format = input.outputFormat(forBus: 0)
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, time in
                broadcaster.broadcast(buffer, time)
            }
            isConfigured = true
        }
        engine.prepare()
        try engine.start()
        isRunning = true
    }

    /// Restarts after an interruption or configuration change.
    func restart() throws {
        guard isConfigured else { return }
        if !engine.isRunning { try engine.start() }
        isRunning = true
    }

    func stop() {
        speechNode.stop()
        earconNode.stop()
        engine.stop()
        isRunning = false
    }
}

/// Delivers each mic buffer to every registered handler. Handlers run on the audio thread, so
/// they must be quick and must not touch main-actor state directly.
final class MicBroadcaster: Sendable {
    typealias Handler = @Sendable (AVAudioPCMBuffer, AVAudioTime) -> Void
    private let handlers = OSAllocatedUnfairLock<[UUID: Handler]>(initialState: [:])

    @discardableResult
    func add(_ handler: @escaping Handler) -> UUID {
        let id = UUID()
        handlers.withLock { $0[id] = handler }
        return id
    }

    func remove(_ id: UUID) {
        _ = handlers.withLock { $0.removeValue(forKey: id) }
    }

    func broadcast(_ buffer: AVAudioPCMBuffer, _ time: AVAudioTime) {
        let current = handlers.withLock { Array($0.values) }
        for handler in current { handler(buffer, time) }
    }
}
