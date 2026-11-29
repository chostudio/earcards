import AVFoundation

/// The single AVAudioEngine shared by speech output and speech input.
///
/// Voice processing is enabled on the input node, which gives Apple's echo cancellation.
/// Text to speech is played through `playerNode` on this same engine, so the canceller has the
/// spoken prompt as its reference and the mic can still hear the user talking over it (barge-in).
@MainActor
final class AudioEngineHub {
    let engine = AVAudioEngine()
    let playerNode = AVAudioPlayerNode()

    /// Receives every mic buffer while the engine runs (fed to the transcriber and the VAD).
    var onMicBuffer: (@Sendable (AVAudioPCMBuffer, AVAudioTime) -> Void)?

    func start(voiceProcessing: Bool) throws {
        // TODO: attach playerNode, enable voice processing, install the input tap, start the engine.
    }

    func stop() {
        // TODO: remove the tap and stop the engine.
    }
}
