import Foundation

/// Drives one review session: owns the state machine and connects audio, speech, input,
/// commands, grading and scheduling.
///
/// Flow: speakingPrompt -> listeningForAnswer -> grading -> speakingFeedback -> next card.
/// Every utterance first goes through `CommandParser`; only non-commands heard while
/// `listeningForAnswer` are graded as answers.
@MainActor
@Observable
final class SessionCoordinator {
    private(set) var state: SessionState = .idle
    private(set) var isLooping = false

    init() {}

    /// Starts reviewing the due cards of a deck.
    func start() async {
        // TODO: build the ReviewQueue, configure the audio session, start input, speak the first prompt.
    }

    /// Handles a parsed voice command (or the equivalent remote/button action).
    func handle(_ command: VoiceCommand) async {
        // TODO: map each command onto a state transition (next, back, replay, loop, ...).
    }

    /// Handles a finished utterance from the active `InputController`.
    func handleUtterance(_ transcript: String) async {
        // TODO: parse as command first; otherwise grade it if we are listening for an answer.
    }

    func stop() {
        // TODO: stop input and speech, tear down pocket mode, persist review logs.
        state = .finished
    }
}
