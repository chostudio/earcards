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
    private var configObserver: NSObjectProtocol?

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

            let format = input.outputFormat(forBus: 0)
            input.installTap(onBus: 0, bufferSize: 1024, format: format, block: Self.tapBlock(for: mic))
            isConfigured = true
            // Enabling voice processing, route changes (AirPods) and sample-rate changes make iOS
            // reconfigure audio and stop the engine. Restart it, or the session goes silent.
            configObserver = NotificationCenter.default.addObserver(
                forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    sessionLog.info("audio: engine configuration changed, restarting")
                    try? self?.restart()
                }
            }
        }
        engine.prepare()
        try engine.start()
        isRunning = true
    }

    /// The mic tap runs on the audio thread. It must be built outside the main actor: a closure
    /// written inside a @MainActor method inherits that isolation and traps when iOS calls it on
    /// the audio thread (found by the simulator tour).
    nonisolated private static func tapBlock(for mic: MicBroadcaster) -> AVAudioNodeTapBlock {
        { buffer, time in mic.broadcast(buffer, time) }
    }

    /// Makes sure the engine is running before playing anything.
    func ensureRunning() {
        guard isConfigured, isRunning, !engine.isRunning else { return }
        do {
            try engine.start()
            sessionLog.info("audio: engine restarted before playback")
        } catch {
            sessionLog.error("audio: engine restart failed: \(error.localizedDescription)")
        }
    }

    /// Restarts after an interruption or configuration change.
    func restart() throws {
        guard isConfigured else { return }
        if !engine.isRunning { try engine.start() }
        isRunning = true
    }

    func stop() {
        if let configObserver { NotificationCenter.default.removeObserver(configObserver) }
        configObserver = nil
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
