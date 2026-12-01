import SwiftUI
import SwiftData

/// Lists decks. New decks can be made by typing, by voice, or by pasting a Quizlet export.
struct DeckListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Deck.name) private var decks: [Deck]
    @State private var showingImport = false
    @State private var showingNewDeck = false
    @State private var showingVoiceBuilder = false
    @State private var openedDeck: Deck?

    var body: some View {
        List {
            Section {
                Button {
                    showingVoiceBuilder = true
                } label: {
                    Label("Build decks by voice", systemImage: "mic.fill")
                        .font(.title3.bold())
                        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                }
                .accessibilityHint("Create a deck, rename one, or add cards by talking")
                .accessibilityIdentifier("voiceBuilder")
            }
            Section {
                ForEach(decks) { deck in
                    NavigationLink {
                        DeckDetailView(deck: deck)
                    } label: {
                        VStack(alignment: .leading) {
                            Text(deck.name).font(.title3.bold())
                            Text("\(deck.cards.count) cards\(deck.gradingStyle == .explain ? ", explain in your own words" : "")")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .onDelete { offsets in
                    offsets.map { decks[$0] }.forEach(modelContext.delete)
                    try? modelContext.save()
                }
            }
        }
        .overlay {
            if decks.isEmpty { ContentUnavailableView("No decks yet", systemImage: "rectangle.stack") }
        }
        .navigationTitle("Decks")
        .navigationDestination(item: $openedDeck) { DeckDetailView(deck: $0) }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button("Import", systemImage: "square.and.arrow.down") { showingImport = true }
                Button("New Deck", systemImage: "plus") { showingNewDeck = true }
                    .accessibilityIdentifier("newDeck")
            }
        }
        .sheet(isPresented: $showingImport) { ImportDeckView() }
        .sheet(isPresented: $showingNewDeck) {
            DeckFormSheet(title: "New Deck", name: "", style: .recall) { name, style in
                let deck = Deck(name: name, gradingStyle: style)
                modelContext.insert(deck)
                try? modelContext.save()
                openedDeck = deck
            }
        }
        .fullScreenCover(isPresented: $showingVoiceBuilder) { VoiceBuilderView(deck: nil) }
    }
}

/// The cards in one deck, with rename, add, edit and delete.
struct DeckDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var deck: Deck
    @State private var showingRename = false
    @State private var editingCard: Card?
    @State private var addingCard = false
    @State private var showingVoiceBuilder = false

    private var sortedCards: [Card] { deck.cards.sorted { $0.front < $1.front } }

    var body: some View {
        List {
            Section {
                Button {
                    showingVoiceBuilder = true
                } label: {
                    Label("Add cards by voice", systemImage: "mic.fill")
                        .font(.title3.bold())
                        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                }
                .accessibilityIdentifier("addByVoice")
                Button {
                    addingCard = true
                } label: {
                    Label("Add card", systemImage: "plus")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                .accessibilityIdentifier("addCard")
            }
            Section("\(deck.cards.count) cards") {
                ForEach(sortedCards) { card in
                    Button {
                        editingCard = card
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(card.front).font(.headline).foregroundStyle(.primary)
                            Text(([card.back] + card.alternates).joined(separator: " / "))
                                .foregroundStyle(.secondary)
                                .lineLimit(3)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityHint("Edit card")
                }
                .onDelete { offsets in
                    let cards = sortedCards
                    offsets.map { cards[$0] }.forEach(modelContext.delete)
                    try? modelContext.save()
                }
            }
        }
        .navigationTitle(deck.name)
        .toolbar {
            Button("Rename", systemImage: "pencil") { showingRename = true }
                .accessibilityIdentifier("renameDeck")
        }
        .sheet(isPresented: $showingRename) {
            DeckFormSheet(title: "Edit Deck", name: deck.name, style: deck.gradingStyle) { name, style in
                deck.name = name
                deck.gradingStyle = style
                try? modelContext.save()
            }
        }
        .sheet(isPresented: $addingCard) { CardEditorSheet(deck: deck, card: nil) }
        .sheet(item: $editingCard) { CardEditorSheet(deck: deck, card: $0) }
        .fullScreenCover(isPresented: $showingVoiceBuilder) { VoiceBuilderView(deck: deck) }
    }
}

/// Name and answer style of a deck, for New Deck and Rename.
struct DeckFormSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    @State var name: String
    @State var style: GradingStyle
    let onSave: (String, GradingStyle) -> Void

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    HStack {
                        TextField("Deck name", text: $name)
                            .font(.title3)
                            .accessibilityIdentifier("deckName")
                        DictationButton(text: $name, prompt: "Say the deck name.")
                    }
                }
                Section {
                    Picker("Answers", selection: $style) {
                        Text("Short answers").tag(GradingStyle.recall)
                        Text("Explain in my own words").tag(GradingStyle.explain)
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } header: {
                    Text("Answers")
                } footer: {
                    Text(style == .explain
                         ? "Answers are graded on ideas, not exact words, by Apple Intelligence. EarCards waits for a two second pause before grading."
                         : "Answers are short words or phrases, checked against the card and any alternates.")
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(trimmed, style)
                        dismiss()
                    }
                    .disabled(trimmed.isEmpty)
                    .accessibilityIdentifier("saveDeck")
                }
            }
        }
    }
}

/// Create or edit one card. Every field can be typed or spoken.
struct CardEditorSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    let deck: Deck
    let card: Card?
    @State private var front = ""
    @State private var back = ""
    @State private var alternates = ""
    @State private var keyPoints = ""

    private var canSave: Bool {
        !front.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !back.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Question") {
                    HStack(alignment: .top) {
                        TextField("What EarCards asks", text: $front, axis: .vertical)
                            .lineLimit(2...8)
                            .accessibilityIdentifier("cardQuestion")
                        DictationButton(text: $front, prompt: "Say the question.")
                    }
                }
                Section("Answer") {
                    HStack(alignment: .top) {
                        TextField("The answer", text: $back, axis: .vertical)
                            .lineLimit(1...8)
                            .accessibilityIdentifier("cardAnswer")
                        DictationButton(text: $back, prompt: "Say the answer.")
                    }
                }
                if deck.gradingStyle == .explain {
                    Section {
                        TextField("One idea per line", text: $keyPoints, axis: .vertical)
                            .lineLimit(2...8)
                    } header: {
                        Text("Key points (optional)")
                    } footer: {
                        Text("The ideas a good answer must include. Used for grading and to tell you what you missed.")
                    }
                } else {
                    Section {
                        TextField("Separate with /", text: $alternates)
                    } header: {
                        Text("Also accept (optional)")
                    }
                }
                if card != nil {
                    Section {
                        Button("Delete Card", role: .destructive) {
                            if let card { modelContext.delete(card) }
                            try? modelContext.save()
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(card == nil ? "New Card" : "Edit Card")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(!canSave)
                        .accessibilityIdentifier("saveCard")
                }
            }
            .onAppear(perform: load)
        }
    }

    private func load() {
        guard let card else { return }
        front = card.front
        back = card.back
        alternates = card.alternates.joined(separator: " / ")
        keyPoints = card.keyPoints.joined(separator: "\n")
    }

    private func save() {
        let target = card ?? Card(front: "", back: "")
        target.front = front.trimmingCharacters(in: .whitespacesAndNewlines)
        target.back = back.trimmingCharacters(in: .whitespacesAndNewlines)
        target.alternates = alternates.split(separator: "/").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        target.keyPoints = keyPoints.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if card == nil {
            target.deck = deck
            modelContext.insert(target)
        }
        try? modelContext.save()
        dismiss()
    }
}

/// A mic button next to a text field: speaks `prompt`, listens once, and fills the field.
struct DictationButton: View {
    @Binding var text: String
    let prompt: String
    @Environment(AppState.self) private var appState
    @State private var composer: VoiceComposer?
    @State private var error: String?

    var body: some View {
        Button {
            if composer != nil { cancel() } else { listen() }
        } label: {
            Image(systemName: composer == nil ? "mic.circle.fill" : "stop.circle.fill")
                .font(.system(size: 34))
                .symbolEffect(.pulse, isActive: composer?.isListening == true)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(composer == nil ? "Speak" : "Stop listening")
        .accessibilityHint(prompt)
        .alert("Voice input unavailable", isPresented: .constant(error != nil)) {
            Button("OK") { error = nil }
        } message: {
            Text(error ?? "")
        }
        .onDisappear { cancel() }
    }

    private func listen() {
        let made = VoiceComposer()
        made.speechRate = appState.speechRate
        composer = made
        Task {
            do {
                try await made.start()
                if let heard = await made.ask(prompt, timeoutSeconds: 15) {
                    text = BuilderReply.cleaned(heard)
                    made.play(.correct)
                }
            } catch {
                self.error = error.localizedDescription
            }
            await made.stop()
            if composer === made { composer = nil }
        }
    }

    private func cancel() {
        guard let composer else { return }
        self.composer = nil
        Task { await composer.stop() }
    }
}

/// Full-screen, hands-free deck building: EarCards asks, you answer.
struct VoiceBuilderView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState
    let deck: Deck?
    @State private var builder: VoiceDeckBuilder?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 24) {
                if let builder {
                    if !builder.deckName.isEmpty {
                        Label(builder.deckName, systemImage: "rectangle.stack")
                            .font(.title3.bold())
                            .foregroundStyle(.secondary)
                    }
                    Text(builder.prompt.isEmpty ? "Starting…" : builder.prompt)
                        .font(.title.bold())
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityAddTraits(.updatesFrequently)

                    if builder.composer.isListening {
                        Label("Listening", systemImage: "waveform")
                            .font(.title3)
                            .foregroundStyle(.tint)
                            .symbolEffect(.variableColor.iterative, isActive: true)
                    }

                    if !builder.draftQuestion.isEmpty || !builder.draftAnswer.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            if !builder.draftQuestion.isEmpty {
                                Text("Question").font(.caption.bold()).foregroundStyle(.secondary)
                                Text(builder.draftQuestion).font(.title3)
                            }
                            if !builder.draftAnswer.isEmpty {
                                Text("Answer").font(.caption.bold()).foregroundStyle(.secondary)
                                Text(builder.draftAnswer).font(.title3)
                            }
                        }
                        .padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 16).fill(.quaternary))
                        .accessibilityElement(children: .combine)
                    }

                    if !builder.composer.lastHeard.isEmpty {
                        Text("Heard: \u{201C}\(builder.composer.lastHeard)\u{201D}")
                            .foregroundStyle(.secondary)
                    }

                    if let error = builder.errorMessage {
                        Text(error).foregroundStyle(.red)
                    }

                    Spacer()

                    if builder.savedCount > 0 {
                        Text("\(builder.savedCount) \(builder.savedCount == 1 ? "card" : "cards") added")
                            .font(.headline)
                    }
                    Text("Say \u{201C}help\u{201D} any time to hear what you can say.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Button {
                    builder?.stop()
                    dismiss()
                } label: {
                    Text(builder?.phase == .finished ? "Close" : "Stop")
                        .font(.title2.bold())
                        .frame(maxWidth: .infinity, minHeight: 64)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("stopVoiceBuilder")
            }
            .padding()
            .navigationTitle(deck == nil ? "Build by Voice" : "Add by Voice")
            .navigationBarTitleDisplayMode(.inline)
        }
        .onAppear {
            guard builder == nil else { return }
            let made = VoiceDeckBuilder(context: modelContext, deck: deck)
            builder = made
            made.run(speechRate: appState.speechRate)
        }
        .onDisappear { builder?.stop() }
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
