import Observation

/// App-wide settings and navigation state shared by every screen.
@MainActor
@Observable
final class AppState {
    /// How the session listens for the user: hold-to-talk or always listening with barge-in.
    var inputMode: InputMode = .pushToTalk
    /// Speech rate multiplier applied to text to speech (1.0 is the system default rate).
    var speechRate: Double = 1.0
    /// When true, the session keeps the screen awake and turns on proximity blanking.
    var pocketModeEnabled = true

    enum InputMode: String, CaseIterable, Identifiable {
        case pushToTalk
        case alwaysListening
        var id: String { rawValue }
    }
}
