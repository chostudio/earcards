import AVFoundation

/// Decides when the user starts and stops talking in always-listening mode.
///
/// Combines an RMS energy gate with the voice-processing speech-activity events. Start of speech
/// triggers barge-in; about 700 ms of silence ends the utterance.
final class VoiceActivityDetector {
    enum Event: Sendable { case speechStarted, speechEnded }

    /// Milliseconds of silence that end an utterance.
    var endSilenceMs: Double = 700

    /// Feeds one mic buffer and returns an event when the speaking state changes.
    func process(_ buffer: AVAudioPCMBuffer) -> Event? {
        // TODO: compute RMS with vDSP, hysteresis on threshold, silence timer.
        nil
    }
}
