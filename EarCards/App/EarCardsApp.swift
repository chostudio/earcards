import SwiftUI
import SwiftData

/// App entry point: builds the SwiftData container and the shared app state.
@main
struct EarCardsApp: App {
    @State private var appState = AppState.shared

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(appState)
        }
        .modelContainer(for: [Deck.self, Card.self, ReviewLog.self])
    }
}
