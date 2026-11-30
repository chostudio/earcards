import SwiftUI
import SwiftData

/// Lists decks and imports new ones by pasting a Quizlet-style export (term, tab, definition).
struct DeckListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Deck.name) private var decks: [Deck]
    @State private var showingImport = false

    var body: some View {
        List {
            ForEach(decks) { deck in
                NavigationLink {
                    DeckDetailView(deck: deck)
                } label: {
                    VStack(alignment: .leading) {
                        Text(deck.name).font(.title3.bold())
                        Text("\(deck.cards.count) cards").foregroundStyle(.secondary)
                    }
                }
            }
            .onDelete { offsets in
                offsets.map { decks[$0] }.forEach(modelContext.delete)
                try? modelContext.save()
            }
        }
        .overlay {
            if decks.isEmpty { ContentUnavailableView("No decks yet", systemImage: "rectangle.stack") }
        }
        .navigationTitle("Decks")
        .toolbar {
            Button("Import", systemImage: "square.and.arrow.down") { showingImport = true }
        }
        .sheet(isPresented: $showingImport) { ImportDeckView() }
    }
}

/// The cards in one deck.
struct DeckDetailView: View {
    let deck: Deck

    var body: some View {
        List(deck.cards) { card in
            VStack(alignment: .leading, spacing: 4) {
                Text(card.front).font(.headline)
                Text(([card.back] + card.alternates).joined(separator: " / ")).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        }
        .navigationTitle(deck.name)
    }
}

/// Paste a Quizlet export: one card per line, term and definition separated by a tab or comma.
struct ImportDeckView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var text = ""

    private var parsed: DeckImporter.DeckFile {
        DeckImporter().parseDelimited(text, name: name.isEmpty ? "Imported Deck" : name)
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Deck name", text: $name)
                Section("Paste cards (term, tab, definition)") {
                    TextEditor(text: $text).frame(minHeight: 200)
                }
                Section { Text("\(parsed.cards.count) cards found") }
            }
            .navigationTitle("Import Deck")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Import") {
                        DeckImporter().insert(parsed, into: modelContext)
                        dismiss()
                    }
                    .disabled(parsed.cards.isEmpty)
                }
            }
        }
    }
}
