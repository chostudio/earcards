import Foundation

/// How well the user recalled a card, on the SM-2 scale used for scheduling.
enum RecallGrade: Int, Codable, Sendable {
    case again = 0
    case hard = 3
    case good = 4
    case easy = 5

    /// Default mapping from a spoken-answer verdict.
    init(_ verdict: Verdict) {
        switch verdict {
        case .correct: self = .good
        case .partial: self = .hard
        case .wrong: self = .again
        }
    }
}

/// Scheduling state carried by each card.
struct SRSState: Codable, Sendable, Equatable {
    var easeFactor: Double = 2.5
    var intervalDays: Int = 0
    var repetitions: Int = 0
    var dueDate: Date = .distantPast
}

/// The SM-2 spaced repetition algorithm (FSRS is a planned upgrade behind the same interface).
struct SM2Scheduler: Sendable {
    /// Returns the card's next scheduling state after a review graded `grade` at `now`.
    func schedule(_ state: SRSState, grade: RecallGrade, now: Date = .now) -> SRSState {
        // TODO: standard SM-2 update of repetitions, interval and ease; due = now + interval.
        state
    }
}
