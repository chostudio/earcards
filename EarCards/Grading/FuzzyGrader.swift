import Foundation

/// Exact and near-exact matching: token-level Levenshtein distance against the expected answer
/// and every alternate, scaled by answer length.
struct FuzzyGrader: AnswerGrader {
    var normalizer = TextNormalizer()

    func grade(spoken: String, expected: String, alternates: [String]) async -> GradeResult? {
        // TODO: exact match -> correct; small edit distance -> correct/partial; else nil.
        nil
    }
}
