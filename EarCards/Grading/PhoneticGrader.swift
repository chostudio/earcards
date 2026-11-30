import Foundation

/// Catches speech-recognition mishearings ("their" vs "there", "mitochondria" heard as
/// "my toe condria") by comparing Metaphone codes instead of spellings.
struct PhoneticGrader: AnswerGrader {
    var normalizer = TextNormalizer()

    func grade(spoken: String, expected: String, alternates: [String]) async -> GradeResult? {
        let spokenTokens = normalizer.tokens(spoken)
        let spokenCodes = spokenTokens.map(Metaphone.encode)
        let spokenKey = spokenCodes.joined()
        guard !spokenKey.isEmpty else { return nil }

        var best = 0.0
        for candidate in [expected] + alternates {
            let candidateTokens = normalizer.tokens(candidate)
            if FuzzyGrader.negates(spokenTokens, candidateTokens) { return nil }
            let codes = candidateTokens.map(Metaphone.encode)
            let key = codes.joined()
            guard !key.isEmpty else { continue }
            if key == spokenKey || FuzzyGrader.containsRun(spokenCodes, codes) && spokenCodes.count - codes.count <= 4 {
                return GradeResult(verdict: .correct, confidence: 0.85, feedback: nil)
            }
            // Short codes are too easy to match by accident; require some length.
            if key.count >= 3 { best = max(best, EditDistance.similarity(spokenKey, key)) }
        }
        if best >= 0.8 { return GradeResult(verdict: .correct, confidence: 0.75, feedback: nil) }
        if best >= 0.65 { return GradeResult(verdict: .partial, confidence: 0.6, feedback: "Close. It's \(expected).") }
        return nil
    }
}
