import SwiftUI
import SwiftData

/// Minimal start screen: one huge "Start review" button (VoiceOver friendly), plus decks and
/// settings. Sample decks are loaded on first launch so a review can start in one tap.
struct HomeView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Query private var decks: [Deck]
    @Query private var cards: [Card]
    @AppStorage("hasSeenWelcome") private var hasSeenWelcome = false
    @State private var showWelcome = false

    var body: some View {
        @Bindable var appState = appState
        NavigationStack {
            VStack(spacing: 24) {
                Button {
                    appState.isSessionActive = true
                } label: {
                    VStack(spacing: 12) {
                        Image(systemName: "headphones")
                            .font(.system(size: 56, weight: .semibold))
                            .accessibilityHidden(true)
                        Text("Start Review")
                            .font(.largeTitle.bold())
                        Text("\(cards.count) cards")
                            .font(.title3)
                    }
                    .frame(maxWidth: .infinity, minHeight: 260)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.roundedRectangle(radius: 32))
                .accessibilityLabel("Start Review")
                .accessibilityValue("\(cards.count) cards")
                .accessibilityHint("Starts a hands-free review. You can put your phone in your pocket.")
                .accessibilityIdentifier("startReview")

                NavigationLink { DeckListView() } label: {
                    Label("Decks (\(decks.count))", systemImage: "rectangle.stack")
                        .font(.title2)
                        .frame(maxWidth: .infinity, minHeight: 64)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("decks")

                NavigationLink { SettingsView() } label: {
                    Label("Settings", systemImage: "gearshape")
                        .font(.title2)
                        .frame(maxWidth: .infinity, minHeight: 64)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("settings")
            }
            .padding()
            .navigationTitle("EarCards")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showWelcome = true } label: {
                        Label("How to use", systemImage: "questionmark.circle")
                    }
                    .accessibilityIdentifier("howToUse")
                }
            }
            .sheet(isPresented: $showWelcome, onDismiss: { hasSeenWelcome = true }) { WelcomeView() }
            .fullScreenCover(isPresented: $appState.isSessionActive) { SessionView(cards: cards) }
            .task {
                DeckImporter().loadSamples(into: modelContext)
                if !hasSeenWelcome && !ProcessInfo.processInfo.arguments.contains("-skipWelcome") {
                    showWelcome = true
                }
            }
        }
    }
}
