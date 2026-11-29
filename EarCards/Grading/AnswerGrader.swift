import Foundation

/// The outcome of grading one spoken answer.
enum Verdict: String, Codable, Sendable {
    case correct
    case partial
    case wrong
}

/// A grader's judgement. `nil` from a grader means "not sure, ask the next grader in the chain".
struct GradeResult: Sendable, Equatable {
    var verdict: Verdict
    /// 0...1, how sure the grader is.
    var confidence: Double
    /// Optional sentence to speak back (for example "Close, it's mitochondria").
    var feedback: String?
}

/// One step of answer grading. `GraderChain` runs graders cheapest first and stops at the first
/// confident result.
protocol AnswerGrader: Sendable {
    func grade(spoken: String, expected: String, alternates: [String]) async -> GradeResult?
}
