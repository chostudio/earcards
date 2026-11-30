import Foundation

/// How well the user recalled a card, on the SM-2 quality scale (0...5) used for scheduling.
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

    var isNew: Bool { repetitions == 0 && intervalDays == 0 }
}

/// The SM-2 spaced repetition algorithm (FSRS is a planned upgrade behind the same interface).
///
/// Intervals go 1 day, 6 days, then previous interval times ease. A failed recall resets the
/// repetition count. Ease moves by the standard SM-2 formula and never drops below 1.3.
struct SM2Scheduler: Sendable {
    var calendar = Calendar(identifier: .gregorian)

    func schedule(_ state: SRSState, grade: RecallGrade, now: Date = .now) -> SRSState {
        var next = state
        let quality = Double(grade.rawValue)

        if grade.rawValue < 3 {
            next.repetitions = 0
            next.intervalDays = 1
        } else {
            switch state.repetitions {
            case 0: next.intervalDays = 1
            case 1: next.intervalDays = 6
            default: next.intervalDays = max(1, Int((Double(state.intervalDays) * state.easeFactor).rounded()))
            }
            next.repetitions = state.repetitions + 1
        }

        next.easeFactor = max(1.3, state.easeFactor + (0.1 - (5 - quality) * (0.08 + (5 - quality) * 0.02)))
        next.dueDate = calendar.date(byAdding: .day, value: next.intervalDays, to: now) ?? now
        return next
    }
}
