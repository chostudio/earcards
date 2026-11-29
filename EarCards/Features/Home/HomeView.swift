import SwiftUI
import SwiftData

/// Minimal start screen: one huge "Start review" button (VoiceOver friendly), plus decks and settings.
struct HomeView: View {
    @Query private var decks: [Deck]
    @State private var showingSession = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Button {
                    showingSession = true
                } label: {
                    Text("Start Review")
                        .font(.largeTitle.bold())
                        .frame(maxWidth: .infinity, minHeight: 200)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityHint("Starts a hands-free review. You can put your phone in your pocket.")

                NavigationLink("Decks (\(decks.count))") { DeckListView() }
                NavigationLink("Settings") { SettingsView() }
            }
            .padding()
            .navigationTitle("EarCards")
            .fullScreenCover(isPresented: $showingSession) { SessionView() }
        }
    }
}
