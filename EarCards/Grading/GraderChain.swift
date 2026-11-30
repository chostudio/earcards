import Foundation

/// Runs graders in order, cheapest first: fuzzy, phonetic, embedding, Foundation Models.
/// Returns the first confident result. If nobody is confident, the most hopeful tentative result
/// is used (so a "close" from the fuzzy grader still counts as partial); with nothing at all, the
/// answer is wrong.
struct GraderChain: Sendable {
    var graders: [any AnswerGrader]
    /// Results below this confidence fall through to the next grader.
    var minimumConfidence: Double = 0.7

    static let standard = GraderChain(graders: [
        FuzzyGrader(),
        PhoneticGrader(),
        EmbeddingGrader(),
        FoundationModelGrader(),
    ])

    /// Cheap graders only, for tests and for devices without Apple Intelligence.
    static let offlineBasic = GraderChain(graders: [FuzzyGrader(), PhoneticGrader()])

    func grade(spoken: String, expected: String, alternates: [String]) async -> GradeResult {
        var tentative: GradeResult?
        for grader in graders {
            guard let result = await grader.grade(spoken: spoken, expected: expected, alternates: alternates) else { continue }
            if result.confidence >= minimumConfidence {
                // A later, stricter grader may not take away partial credit an earlier one found
                // ("carbon" for "carbon dioxide" stays partial even if the model says wrong).
                if let tentative, Self.rank(tentative.verdict) > Self.rank(result.verdict) { return tentative }
                return result
            }
            if tentative == nil || Self.rank(result.verdict) > Self.rank(tentative!.verdict) {
                tentative = result
            }
        }
        return tentative ?? GradeResult(verdict: .wrong, confidence: 1, feedback: nil)
    }

    private static func rank(_ verdict: Verdict) -> Int {
        switch verdict {
        case .wrong: 0
        case .partial: 1
        case .correct: 2
        }
    }
}
