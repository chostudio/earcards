import Foundation

/// Catches speech-recognition mishearings ("their" vs "there", "Mitochondria" vs "my toe
/// condria") by comparing Double Metaphone codes instead of spellings.
struct PhoneticGrader: AnswerGrader {
    var normalizer = TextNormalizer()

    func grade(spoken: String, expected: String, alternates: [String]) async -> GradeResult? {
        // TODO: metaphone codes per token, compare joined codes with edit distance.
        nil
    }
}
