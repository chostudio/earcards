import Foundation

/// The states of one review session. Any state can be interrupted by a voice command.
enum SessionState: Equatable, Sendable {
    case idle
    /// Reading the front of the card aloud.
    case speakingPrompt(cardID: UUID)
    /// Waiting for the user's spoken answer (or a command).
    case listeningForAnswer(cardID: UUID)
    /// Running the grader chain on what the user said.
    case grading(cardID: UUID, transcript: String)
    /// Speaking "correct" or the right answer back.
    case speakingFeedback(cardID: UUID, verdict: Verdict)
    case paused
    case finished
}
