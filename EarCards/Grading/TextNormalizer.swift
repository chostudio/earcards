import Foundation

/// Puts spoken and expected answers into one comparable form: lowercase, no punctuation or
/// diacritics, numbers as words, contractions expanded, filler words and articles dropped.
struct TextNormalizer: Sendable {
    func normalize(_ text: String) -> String {
        // TODO: folding, punctuation strip, number spelling (NumberFormatter .spellOut), contractions.
        text.lowercased()
    }

    func tokens(_ text: String) -> [String] {
        normalize(text).split(separator: " ").map(String.init)
    }
}
