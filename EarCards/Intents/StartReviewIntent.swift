import AppIntents

/// "Hey Siri, start my EarCards review": opens the app straight into a session, so it can be
/// started without looking at the screen.
struct StartReviewIntent: AppIntent {
    static let title: LocalizedStringResource = "Start EarCards Review"
    static let description = IntentDescription("Starts a hands-free flashcard review.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AppState.shared.isSessionActive = true
        return .result()
    }
}

/// Registers the Siri phrases with no setup needed by the user.
struct EarCardsShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartReviewIntent(),
            phrases: [
                "Start my \(.applicationName) review",
                "Review with \(.applicationName)",
                "Quiz me with \(.applicationName)",
            ],
            shortTitle: "Start Review",
            systemImageName: "headphones"
        )
    }
}
