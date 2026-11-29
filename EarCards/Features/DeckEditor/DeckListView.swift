import SwiftUI
import SwiftData

/// Lists decks; import and editing come later (paste a Quizlet export, or load a sample deck).
struct DeckListView: View {
    @Query(sort: \Deck.name) private var decks: [Deck]

    var body: some View {
        List(decks) { deck in
            Text("\(deck.name): \(deck.cards.count) cards")
        }
        .overlay {
            if decks.isEmpty { ContentUnavailableView("No decks yet", systemImage: "rectangle.stack") }
        }
        .navigationTitle("Decks")
        // TODO: import button (DeckImporter), sample deck loader, card editor.
    }
}
