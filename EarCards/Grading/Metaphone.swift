import Foundation

/// The original Metaphone algorithm (Lawrence Philips, 1990): a phonetic key that maps words
/// which sound alike to the same code, for example "there" and "their" both become "0R".
/// Used to forgive speech-recognition mishearings.
enum Metaphone {
    static func encode(_ word: String) -> String {
        var letters = Array(word.uppercased().filter { $0.isLetter && $0.isASCII })
        guard !letters.isEmpty else { return "" }

        // Initial letter exceptions.
        let start = String(letters.prefix(2))
        switch start {
        case "AE", "GN", "KN", "PN", "WR": letters.removeFirst()
        case "WH": letters = ["W"] + letters.dropFirst(2)
        default: break
        }
        if letters.first == "X" { letters[0] = "S" }

        let vowels: Set<Character> = ["A", "E", "I", "O", "U"]
        func at(_ i: Int) -> Character? { letters.indices.contains(i) ? letters[i] : nil }
        func isVowel(_ i: Int) -> Bool { at(i).map(vowels.contains) ?? false }

        var code = ""
        var i = 0
        while i < letters.count {
            let c = letters[i]
            // Skip duplicate adjacent letters, except C.
            if c != "C", i > 0, letters[i - 1] == c { i += 1; continue }
            let next = at(i + 1)
            let prev = i > 0 ? letters[i - 1] : nil

            switch c {
            case "A", "E", "I", "O", "U":
                if i == 0 { code.append(c) }
            case "B":
                if !(prev == "M" && i == letters.count - 1) { code.append("B") }
            case "C":
                if next == "I", at(i + 2) == "A" {
                    code.append("X")
                } else if next == "H" {
                    code.append(prev == "S" ? "K" : "X")
                    i += 1
                } else if let next, "IEY".contains(next) {
                    if prev != "S" { code.append("S") }
                } else {
                    code.append("K")
                }
            case "D":
                if next == "G", let after = at(i + 2), "EIY".contains(after) {
                    code.append("J"); i += 1
                } else {
                    code.append("T")
                }
            case "G":
                if next == "H", !(i + 2 >= letters.count || isVowel(i + 2)) {
                    // Silent GH, as in "night".
                } else if next == "N", i + 2 == letters.count || (at(i + 2) == "E" && at(i + 3) == "D" && i + 4 == letters.count) {
                    // Silent G, as in "sign" and "signed".
                } else if let next, "IEY".contains(next), prev != "G" {
                    code.append("J")
                } else {
                    code.append("K")
                }
            case "H":
                if let prev, "CSPTG".contains(prev) {
                    // Part of a digraph handled elsewhere.
                } else if i > 0, isVowel(i - 1), !isVowel(i + 1) {
                    // Silent after a vowel with no vowel following.
                } else {
                    code.append("H")
                }
            case "K":
                if prev != "C" { code.append("K") }
            case "P":
                if next == "H" { code.append("F"); i += 1 } else { code.append("P") }
            case "Q":
                code.append("K")
            case "S":
                if next == "H" {
                    code.append("X"); i += 1
                } else if next == "I", let after = at(i + 2), "OA".contains(after) {
                    code.append("X")
                } else {
                    code.append("S")
                }
            case "T":
                if next == "I", let after = at(i + 2), "OA".contains(after) {
                    code.append("X")
                } else if next == "H" {
                    code.append("0"); i += 1
                } else if !(next == "C" && at(i + 2) == "H") {
                    code.append("T")
                }
            case "V":
                code.append("F")
            case "W", "Y":
                if isVowel(i + 1) { code.append(c) }
            case "X":
                code.append("KS")
            case "Z":
                code.append("S")
            default:
                code.append(c)
            }
            i += 1
        }
        return code
    }
}
