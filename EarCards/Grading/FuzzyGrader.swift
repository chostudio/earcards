import Foundation

/// Exact and near-exact matching against the expected answer and every alternate.
///
/// - Exact match after normalization: correct.
/// - The answer said inside a short hedge ("I think it's mitochondria"): correct.
/// - Small spelling-level difference (speech engines often split or merge words): correct, or
///   a tentative partial that later graders may upgrade.
/// - Silence: wrong.
struct FuzzyGrader: AnswerGrader {
    var normalizer = TextNormalizer()
    /// How many extra words around the answer still count as "said the answer".
    var maxHedgeWords = 5

    func grade(spoken: String, expected: String, alternates: [String]) async -> GradeResult? {
        let spokenTokens = normalizer.tokens(spoken)
        guard !spokenTokens.isEmpty else {
            return GradeResult(verdict: .wrong, confidence: 1, feedback: nil)
        }
        let spokenJoined = spokenTokens.joined()
        var bestSimilarity = 0.0

        for candidate in [expected] + alternates {
            let candidateTokens = normalizer.tokens(candidate)
            guard !candidateTokens.isEmpty else { continue }
            if candidateTokens == spokenTokens || candidateTokens.joined() == spokenJoined {
                return GradeResult(verdict: .correct, confidence: 1, feedback: nil)
            }
            if Self.containsRun(spokenTokens, candidateTokens),
               spokenTokens.count - candidateTokens.count <= maxHedgeWords {
                if Self.negates(spokenTokens, candidateTokens) {
                    // "not mitochondria": the answer was said, but denied.
                    return GradeResult(verdict: .wrong, confidence: 0.8, feedback: "It is \(expected).")
                }
                return GradeResult(verdict: .correct, confidence: 0.9, feedback: nil)
            }
            bestSimilarity = max(bestSimilarity, EditDistance.similarity(spokenJoined, candidateTokens.joined()))
        }

        if bestSimilarity >= 0.85 {
            return GradeResult(verdict: .correct, confidence: 0.85, feedback: nil)
        }
        if bestSimilarity >= 0.7 {
            return GradeResult(verdict: .partial, confidence: 0.6, feedback: "Close. It's \(expected).")
        }
        // Multi-word answers: most of the key words present counts as partial.
        let keyWords = normalizer.tokens(expected).filter { $0.count > 2 }
        if keyWords.count >= 2 {
            let found = keyWords.filter { word in
                spokenTokens.contains { EditDistance.similarity($0, word) >= 0.8 }
            }.count
            let coverage = Double(found) / Double(keyWords.count)
            if coverage >= 0.99 { return GradeResult(verdict: .correct, confidence: 0.75, feedback: nil) }
            if coverage >= 0.5 { return GradeResult(verdict: .partial, confidence: 0.6, feedback: "Partly. It's \(expected).") }
        }
        return nil
    }

    static func containsRun(_ haystack: [String], _ needle: [String]) -> Bool {
        guard needle.count <= haystack.count else { return false }
        for start in 0...(haystack.count - needle.count) where Array(haystack[start..<start + needle.count]) == needle {
            return true
        }
        return false
    }

    /// "not mitochondria" must not count as saying "mitochondria".
    static func negates(_ spoken: [String], _ candidate: [String]) -> Bool {
        let negations: Set<String> = ["not", "no", "never", "isnt"]
        return spoken.contains(where: negations.contains) && !candidate.contains(where: negations.contains)
    }
}
