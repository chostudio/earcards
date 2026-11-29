import Foundation

/// Short non-speech sounds that mark state changes for someone who is not looking at the screen.
enum Earcon: String, CaseIterable, Sendable {
    case listening
    case correct
    case partial
    case wrong
    case sessionDone
}

/// Plays earcons through the shared engine so they are also echo cancelled.
@MainActor
final class EarconPlayer {
    func play(_ earcon: Earcon) {
        // TODO: load buffers from Resources/Earcons (or synthesize tones) and schedule on the hub.
    }
}
