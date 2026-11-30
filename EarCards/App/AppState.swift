import Observation

/// App-wide settings and navigation state shared by every screen.
///
/// A single shared instance, so App Intents ("start my review") can reach it.
@MainActor
@Observable
final class AppState {
    static let shared = AppState()

    /// How the session listens for the user: hold-to-talk or always listening with barge-in.
    var inputMode: InputMode = .alwaysListening
    /// Speech rate multiplier applied to text to speech (1.0 is the system default rate).
    var speechRate: Double = 1.0
    /// When true, the session keeps the screen awake and turns on proximity blanking.
    var pocketModeEnabled = true
    /// True while the session screen is shown.
    var isSessionActive = false

    enum InputMode: String, CaseIterable, Identifiable {
        case pushToTalk
        case alwaysListening
        var id: String { rawValue }
    }
}
