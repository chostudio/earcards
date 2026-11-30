import Foundation

/// Puts spoken and expected answers into one comparable form: lowercase, no punctuation or
/// diacritics, numbers as words, contractions expanded, filler words and articles dropped.
///
/// "The Mitochondria!" and "mitochondria" both become "mitochondria"; "CO2" becomes "co two";
/// "adiós" becomes "adios".
struct TextNormalizer: Sendable {
    static let contractions: [String: String] = [
        "it's": "it is", "that's": "that is", "what's": "what is", "there's": "there is",
        "i'm": "i am", "you're": "you are", "we're": "we are", "they're": "they are",
        "don't": "do not", "doesn't": "does not", "didn't": "did not", "isn't": "is not",
        "aren't": "are not", "wasn't": "was not", "can't": "cannot", "won't": "will not",
        "i've": "i have", "let's": "let us", "i'd": "i would", "he's": "he is", "she's": "she is",
    ]
    static let fillers: Set<String> = ["um", "uh", "uhm", "umm", "er", "erm", "hmm", "ah", "eh"]
    static let articles: Set<String> = ["the", "a", "an"]

    func normalize(_ text: String) -> String {
        tokens(text).joined(separator: " ")
    }

    func tokens(_ text: String) -> [String] {
        let folded = text
            .replacingOccurrences(of: "\u{2019}", with: "'")
            .folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: nil)
            .lowercased()

        var words: [String] = []
        for raw in folded.split(whereSeparator: { $0.isWhitespace }) {
            let trimmed = String(raw).trimmingCharacters(in: CharacterSet.punctuationCharacters.subtracting(["'"]))
            if let expanded = Self.contractions[trimmed] {
                words.append(contentsOf: expanded.split(separator: " ").map(String.init))
            } else {
                words.append(trimmed)
            }
        }

        var result: [String] = []
        for word in words {
            // Possessives and stray apostrophes: "cell's" -> "cells" is close enough for grading.
            let cleaned = word.replacingOccurrences(of: "'", with: "").unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : " " }
            for piece in String(cleaned).split(separator: " ") {
                for part in Self.splitLettersAndDigits(String(piece)) {
                    if part.allSatisfy(\.isNumber), let number = Int(part) {
                        result.append(contentsOf: Self.spellOut(number))
                    } else if !Self.fillers.contains(part), !Self.articles.contains(part) {
                        result.append(part)
                    }
                }
            }
        }
        return result
    }

    /// "co2" -> ["co", "2"].
    static func splitLettersAndDigits(_ word: String) -> [String] {
        var parts: [String] = []
        var current = ""
        var currentIsDigit: Bool?
        for character in word {
            let isDigit = character.isNumber
            if let currentIsDigit, currentIsDigit != isDigit {
                parts.append(current)
                current = ""
            }
            current.append(character)
            currentIsDigit = isDigit
        }
        if !current.isEmpty { parts.append(current) }
        return parts
    }

    /// Spells a number the way people say it; years are read as years ("1945" -> "nineteen forty five").
    static func spellOut(_ number: Int) -> [String] {
        if (1100...2099).contains(number), !(2000...2009).contains(number), number % 100 != 0 || number < 2000 {
            let high = number / 100, low = number % 100
            let tail = low == 0 ? ["hundred"] : (low < 10 ? ["oh"] + plainSpellOut(low) : plainSpellOut(low))
            return plainSpellOut(high) + tail
        }
        return plainSpellOut(number)
    }

    static func plainSpellOut(_ number: Int) -> [String] {
        let formatter = NumberFormatter()
        formatter.numberStyle = .spellOut
        formatter.locale = Locale(identifier: "en_US")
        let words = formatter.string(from: NSNumber(value: number)) ?? String(number)
        return words.split(whereSeparator: { $0 == " " || $0 == "-" }).map(String.init)
    }
}
