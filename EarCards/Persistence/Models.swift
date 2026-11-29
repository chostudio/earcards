import Foundation
import SwiftData

/// A named set of flashcards with the language its text should be spoken in.
@Model
final class Deck {
    var id = UUID()
    var name: String
    /// BCP 47 code used to pick the text to speech voice and recognizer locale, for example "en-US".
    var language: String
    @Relationship(deleteRule: .cascade, inverse: \Card.deck) var cards: [Card] = []

    init(name: String, language: String = "en-US") {
        self.name = name
        self.language = language
    }
}

/// One flashcard: the prompt that is read aloud, the expected answer, and accepted alternates.
@Model
final class Card {
    var id = UUID()
    var front: String
    var back: String
    var alternates: [String] = []
    var srs = SRSState()
    var deck: Deck?

    init(front: String, back: String, alternates: [String] = []) {
        self.front = front
        self.back = back
        self.alternates = alternates
    }
}

/// One review event, kept for stats and for future FSRS training.
@Model
final class ReviewLog {
    var cardID: UUID
    var date: Date
    var transcript: String
    var verdictRaw: String
    var gradeRaw: Int

    init(cardID: UUID, date: Date = .now, transcript: String, verdict: Verdict, grade: RecallGrade) {
        self.cardID = cardID
        self.date = date
        self.transcript = transcript
        self.verdictRaw = verdict.rawValue
        self.gradeRaw = grade.rawValue
    }
}
