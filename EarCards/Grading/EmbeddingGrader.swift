import Foundation
import NaturalLanguage

/// Meaning-level matching with `NLEmbedding` sentence embeddings, so a paraphrase of a
/// definition-style answer can still count.
struct EmbeddingGrader: AnswerGrader {
    /// Cosine distance below which the answer counts as correct.
    var correctThreshold: Double = 0.35
    /// Cosine distance below which the answer counts as partial.
    var partialThreshold: Double = 0.6

    func grade(spoken: String, expected: String, alternates: [String]) async -> GradeResult? {
        // TODO: NLEmbedding.sentenceEmbedding(for: .english)?.distance(between:and:).
        nil
    }
}
