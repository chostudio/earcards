import AppIntents

/// "Hey Siri, start my EarCards review": opens the app straight into a session, so it can be
/// started without looking at the screen.
struct StartReviewIntent: AppIntent {
    static let title: LocalizedStringResource = "Start EarCards Review"
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        // TODO: tell AppState to start a session on the default deck.
        .result()
    }
}
