import Foundation
import NaturalLanguage

/// Meaning-level matching with `NLEmbedding` sentence embeddings, so a paraphrase of a
/// definition-style answer can still count. Only used for answers of three or more words;
/// for single words, "close in meaning" is not the same as correct.
struct EmbeddingGrader: AnswerGrader {
    /// Cosine distance below which the answer counts as correct.
    var correctThreshold: Double = 0.35
    /// Cosine distance below which the answer counts as partial.
    var partialThreshold: Double = 0.6
    var normalizer = TextNormalizer()

    func grade(spoken: String, expected: String, alternates: [String]) async -> GradeResult? {
        guard normalizer.tokens(expected).count >= 3,
              let embedding = NLEmbedding.sentenceEmbedding(for: .english) else { return nil }
        let said = normalizer.normalize(spoken)
        guard !said.isEmpty else { return nil }

        let distance = ([expected] + alternates)
            .map { embedding.distance(between: said, and: normalizer.normalize($0), distanceType: .cosine) }
            .min() ?? 2
        if distance < correctThreshold { return GradeResult(verdict: .correct, confidence: 0.75, feedback: nil) }
        if distance < partialThreshold { return GradeResult(verdict: .partial, confidence: 0.65, feedback: "Partly. It's \(expected).") }
        return nil
    }
}
