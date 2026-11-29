import Foundation

/// Runs graders in order, cheapest first: fuzzy, phonetic, embedding, Foundation Models.
/// Returns the first confident result; if nobody is sure, the answer is wrong.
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

    func grade(spoken: String, expected: String, alternates: [String]) async -> GradeResult {
        for grader in graders {
            if let result = await grader.grade(spoken: spoken, expected: expected, alternates: alternates),
               result.confidence >= minimumConfidence {
                return result
            }
        }
        return GradeResult(verdict: .wrong, confidence: 1, feedback: nil)
    }
}
