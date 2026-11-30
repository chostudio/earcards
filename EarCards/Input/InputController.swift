import Foundation

/// A finished utterance: what the user said in one turn.
struct Utterance: Sendable, Equatable {
    var transcript: String
}

/// How the session gets the user's speech. Two implementations share this interface:
/// `PushToTalkInput` (hold the screen while talking) and `AlwaysListeningInput` (talk any time,
/// including over the app's own voice).
@MainActor
protocol InputController: AnyObject {
    /// Called when the user begins speaking (used to cut off text to speech).
    var onSpeechStart: (() -> Void)? { get set }
    /// Called with each finished utterance.
    var onUtterance: ((Utterance) -> Void)? { get set }
    /// Words to bias recognition toward (the deck's answers), where the engine supports it.
    var contextualStrings: [String] { get set }
    /// The recognizer used for the next utterance (switched per card for other-language answers).
    var transcriber: any Transcriber { get set }
    /// True while the user is mid-utterance.
    var isCapturing: Bool { get }

    func activate() async throws
    func deactivate() async
}
