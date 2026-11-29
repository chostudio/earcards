import Foundation

/// Hold-to-talk input: touch down anywhere starts a recognition pass, lifting the finger ends it
/// and delivers the utterance. No false triggers, so it is the reliable fallback mode.
@MainActor
final class PushToTalkInput: InputController {
    var onSpeechStart: (() -> Void)?
    var onUtterance: ((Utterance) -> Void)?

    func activate() async throws {}
    func deactivate() async {}

    /// Called by the full-screen hold surface on touch down.
    func pressBegan() {
        // TODO: play the listening earcon, start the transcriber, forward mic buffers.
    }

    /// Called on touch up: finalize and deliver the transcript.
    func pressEnded() {
        // TODO: finish the transcriber and call onUtterance with the final text.
    }
}
