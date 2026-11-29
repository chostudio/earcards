import AVFoundation

/// Text to speech that renders `AVSpeechSynthesizer` output into buffers and plays them on the
/// shared engine's player node (so echo cancellation can remove it from the mic signal).
///
/// `stop()` is what barge-in calls the moment the user starts talking.
@MainActor
final class Speaker {
    private let synthesizer = AVSpeechSynthesizer()

    /// Speaks `text` and returns when playback finishes or is stopped.
    func speak(_ text: String, language: String, rate: Double) async {
        // TODO: synthesizer.write(utterance) { buffer in convert + schedule on playerNode }.
    }

    func stop() {
        // TODO: stop the synthesizer and the player node immediately.
    }
}
