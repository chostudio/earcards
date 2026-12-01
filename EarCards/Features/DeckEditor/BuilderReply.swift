import Foundation

/// What the user said to the voice deck builder: a builder command, or free text (a deck name,
/// a question, an answer).
enum BuilderReply: Hashable, Sendable {
    case newDeck, rename, addCard, save, redo, discard, done, help
    case text(String)

    private static let phrases: [BuilderReply: [String]] = [
        .newDeck: ["new deck", "create deck", "create a deck", "create a new deck", "make a deck", "make a new deck", "add a deck", "add deck"],
        .rename: ["rename", "rename deck", "rename it", "rename the deck", "rename this deck", "change the name", "change name"],
        .addCard: ["add card", "add a card", "add cards", "new card", "add a new card", "add flashcard", "add a flashcard", "add flashcards", "at card", "add car"],
        .save: ["save", "save it", "save card", "save that", "yes", "yeah", "yep", "keep it", "sounds good", "safe"],
        .redo: ["redo", "redo it", "again", "try again", "start over", "do it again", "re do"],
        .discard: ["discard", "discard it", "delete", "delete it", "cancel", "scrap it", "throw it away", "no"],
        .done: ["done", "i'm done", "im done", "finish", "finished", "stop", "that's all", "thats all", "exit", "quit", "all done", "that's it", "thats it"],
        .help: ["help", "held", "what can i say", "commands"],
    ]

    private static let filler: Set<String> = ["please", "okay", "ok", "um", "uh", "so", "and", "now", "hey", "alright"]

    /// Normalizes and matches the whole utterance against the command phrases. Anything else is
    /// text, returned with its original wording (trailing period removed).
    static func parse(_ raw: String) -> BuilderReply {
        let key = normalizedKey(raw)
        for (reply, list) in phrases where list.contains(key) { return reply }
        return .text(cleaned(raw))
    }

    static func normalizedKey(_ raw: String) -> String {
        let lowered = raw.lowercased()
            .replacingOccurrences(of: "\u{2019}", with: "'")
        let words = lowered
            .components(separatedBy: CharacterSet.letters.union(.decimalDigits).union(CharacterSet(charactersIn: "'")).inverted)
            .filter { !$0.isEmpty && !filler.contains($0) }
        return words.joined(separator: " ")
    }

    /// Trims whitespace and a single trailing period ("Mitochondria." becomes "Mitochondria").
    static func cleaned(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasSuffix("."), !text.hasSuffix("..") { text.removeLast() }
        return text
    }

    /// Dictated questions come back without a question mark; add one when the sentence starts
    /// like a question, so the card reads (and is spoken) as one.
    static func asQuestion(_ text: String) -> String {
        let starters = ["what", "who", "whom", "whose", "when", "where", "why", "how", "which", "is", "are", "was", "were",
                        "do", "does", "did", "can", "could", "should", "would", "will", "name", "define", "explain"]
        guard let first = text.split(separator: " ").first?.lowercased(), starters.contains(first),
              let last = text.last, !".?!".contains(last) else { return text }
        let interrogative = !["name", "define", "explain"].contains(first)
        return text + (interrogative ? "?" : ".")
    }

    /// Every phrase, for recognition hints.
    static var allPhrases: [String] { phrases.values.flatMap { $0 } }

    /// The deck whose name best matches what was said, if any is close enough.
    static func matchDeck(_ said: String, among names: [String]) -> String? {
        let target = normalizedKey(said).replacingOccurrences(of: " deck", with: "")
        guard !target.isEmpty else { return nil }
        var best: (name: String, score: Double)?
        for name in names {
            let candidate = normalizedKey(name)
            let score: Double
            if candidate == target {
                score = 0
            } else if candidate.contains(target) || target.contains(candidate) {
                score = 0.1
            } else {
                let distance = EditDistance.distance(Array(candidate), Array(target))
                score = Double(distance) / Double(max(candidate.count, target.count))
            }
            if score <= 0.34, best == nil || score < best!.score { best = (name, score) }
        }
        return best?.name
    }
}
