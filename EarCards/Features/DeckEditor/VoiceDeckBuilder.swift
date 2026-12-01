import Foundation
import SwiftData

/// The spoken conversation for building decks hands-free:
/// pick or create a deck, rename it, and add cards (question, then answer, then confirm).
@MainActor
@Observable
final class VoiceDeckBuilder {
    enum Phase: Equatable {
        case starting
        case choosingDeck
        case deckMenu
        case naming
        case question
        case answer
        case confirming
        case finished
    }

    private(set) var phase: Phase = .starting
    private(set) var prompt = ""
    private(set) var deckName = ""
    private(set) var draftQuestion = ""
    private(set) var draftAnswer = ""
    private(set) var savedCount = 0
    private(set) var errorMessage: String?
    let composer = VoiceComposer()

    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private var deck: Deck?
    @ObservationIgnored private var task: Task<Void, Never>?

    init(context: ModelContext, deck: Deck?) {
        self.context = context
        self.deck = deck
        self.deckName = deck?.name ?? ""
    }

    func run(speechRate: Double) {
        task = Task {
            composer.speechRate = speechRate
            do { try await composer.start() } catch {
                errorMessage = error.localizedDescription
                phase = .finished
                return
            }
            if deck == nil {
                guard await chooseDeck() else { return await end() }
            }
            await deckMenu()
            await end()
        }
    }

    func stop() {
        task?.cancel()
        Task { await composer.stop() }
        phase = .finished
    }

    // MARK: Conversation

    private func ask(_ text: String, phase: Phase, hints: [String] = []) async -> String? {
        guard !Task.isCancelled else { return nil }
        self.phase = phase
        prompt = text
        // One retry after silence, then give up.
        for attempt in 0..<2 {
            let spoken = attempt == 0 ? text : "I didn't hear anything. \(text)"
            if let reply = await composer.ask(spoken, hints: hints + BuilderReply.allPhrases) { return reply }
            if Task.isCancelled { return nil }
        }
        return nil
    }

    /// Returns false when the user is done or silent.
    private func chooseDeck() async -> Bool {
        var intro = true
        while !Task.isCancelled {
            let names = deckNames()
            let list = names.isEmpty ? "" : " Your decks are: \(names.joined(separator: ", "))."
            let question = intro ? "Say new deck, or the name of a deck to edit.\(list)" : "Say new deck, a deck name, or done."
            intro = false
            guard let reply = await ask(question, phase: .choosingDeck, hints: names) else { return false }
            switch BuilderReply.parse(reply) {
            case .newDeck:
                if await createDeck() { return true }
            case .done:
                return false
            case .help:
                await composer.say("Say new deck to make one, or say a deck's name to add cards or rename it.")
            case .text(let said):
                if let match = BuilderReply.matchDeck(said, among: names), let found = fetchDeck(named: match) {
                    use(found)
                    return true
                }
                await composer.say("I couldn't find a deck called \(said).")
            default:
                await composer.say("Say new deck, or a deck's name.")
            }
        }
        return false
    }

    private func createDeck() async -> Bool {
        guard let name = await askName("What should the new deck be called?") else { return false }
        let created = Deck(name: name)
        context.insert(created)
        try? context.save()
        use(created)
        composer.play(.correct)
        await composer.say("Created \(name).")
        return true
    }

    private func askName(_ question: String) async -> String? {
        while !Task.isCancelled {
            guard let reply = await ask(question, phase: .naming) else { return nil }
            switch BuilderReply.parse(reply) {
            case .done, .discard: return nil
            case .text(let name) where !name.isEmpty: return name
            default: await composer.say("That sounded like a command. Say the name you want.")
            }
        }
        return nil
    }

    private func deckMenu() async {
        var first = true
        while !Task.isCancelled, let deck {
            let question = first
                ? "Editing \(deck.name), \(deck.cards.count) cards. Say add card, rename, or done."
                : "Say add card, rename, or done."
            first = false
            guard let reply = await ask(question, phase: .deckMenu) else { return }
            switch BuilderReply.parse(reply) {
            case .addCard, .save:
                await addCards()
            case .rename:
                if let name = await askName("What's the new name for \(deck.name)?") {
                    deck.name = name
                    deckName = name
                    try? context.save()
                    composer.play(.correct)
                    await composer.say("Renamed to \(name).")
                }
            case .newDeck:
                _ = await createDeck()
                first = true
            case .done, .discard:
                return
            case .help:
                await composer.say("Say add card to record a question and answer. Say rename to change the deck's name. Say done to finish.")
            case .redo, .text:
                await composer.say("I didn't catch a command.")
            }
        }
    }

    /// Records cards until the user says done.
    private func addCards() async {
        var firstCard = true
        while !Task.isCancelled, let deck {
            draftQuestion = ""
            draftAnswer = ""
            let questionPrompt = firstCard ? "Say the question." : "Say the next question, or done."
            firstCard = false
            guard let q = await ask(questionPrompt, phase: .question) else { return }
            switch BuilderReply.parse(q) {
            case .done, .discard: return
            case .text(let question):
                draftQuestion = BuilderReply.asQuestion(question)
            default:
                await composer.say("That's a command word. Say the question as a full sentence.")
                continue
            }

            guard let a = await ask("Now say the answer.", phase: .answer) else { return }
            draftAnswer = BuilderReply.cleaned(a)

            confirm: while !Task.isCancelled {
                guard let reply = await ask("Question: \(draftQuestion). Answer: \(draftAnswer). Say save, redo, or discard.",
                                            phase: .confirming) else { return }
                switch BuilderReply.parse(reply) {
                case .save:
                    insertCard(into: deck)
                    composer.play(.correct)
                    await composer.say("Saved.")
                    break confirm
                case .done:
                    insertCard(into: deck)
                    composer.play(.correct)
                    await composer.say("Saved. \(savedCount) \(savedCount == 1 ? "card" : "cards") added.")
                    return
                case .redo:
                    await composer.say("Okay, let's record it again.")
                    break confirm
                case .discard:
                    await composer.say("Discarded.")
                    break confirm
                default:
                    await composer.say("Say save, redo, or discard.")
                }
            }
        }
    }

    private func insertCard(into deck: Deck) {
        let card = Card(front: draftQuestion, back: draftAnswer)
        card.deck = deck
        context.insert(card)
        try? context.save()
        savedCount += 1
    }

    private func end() async {
        guard !Task.isCancelled else { return }
        phase = .finished
        prompt = savedCount > 0 ? "Added \(savedCount) \(savedCount == 1 ? "card" : "cards")." : "Done."
        await composer.say(prompt)
        await composer.stop()
    }

    // MARK: Data

    private func use(_ deck: Deck) {
        self.deck = deck
        deckName = deck.name
    }

    private func deckNames() -> [String] {
        ((try? context.fetch(FetchDescriptor<Deck>(sortBy: [SortDescriptor(\.name)]))) ?? []).map(\.name)
    }

    private func fetchDeck(named name: String) -> Deck? {
        try? context.fetch(FetchDescriptor<Deck>(predicate: #Predicate { $0.name == name })).first
    }
}
