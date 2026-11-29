import Foundation

/// Always-listening input with barge-in: the mic stays open (with echo cancellation) for the whole
/// session. The VAD detects speech onset, fires `onSpeechStart` so the coordinator can stop text to
/// speech, and the utterance ends after a silence or when the transcriber finalizes.
@MainActor
final class AlwaysListeningInput: InputController {
    var onSpeechStart: (() -> Void)?
    var onUtterance: ((Utterance) -> Void)?
    var contextualStrings: [String] = []
    private(set) var isCapturing = false

    func activate() async throws {
        // TODO: start the hub with voice processing, run VAD on every buffer, open a transcriber pass per utterance.
    }

    func deactivate() async {
        // TODO: close the current pass and stop listening.
    }
}
