import Foundation

/// Turns a transcript into a `VoiceCommand` when it is one, using the phrases in
/// `CommandLexicon.json`. Anything that does not match is treated as an answer.
///
/// Only a whole short utterance counts as a command (after dropping politeness words like "okay"
/// and "please"), so an answer that merely contains "next" (for example "next of kin") is graded
/// as an answer.
struct CommandParser: Sendable {
    /// Normalized phrase to command.
    private let table: [String: VoiceCommand]
    /// Utterances longer than this are never commands.
    var maxWords = 5

    static let politeness: Set<String> = ["ok", "okay", "please", "um", "uh", "hey", "so", "and", "now", "um", "alright", "earcards"]

    /// Every command phrase, used to bias speech recognition toward commands.
    var phrases: [String] { Array(table.keys) }

    init(lexicon: [VoiceCommand: [String]]) {
        var table: [String: VoiceCommand] = [:]
        for (command, phrases) in lexicon {
            for phrase in phrases { table[Self.normalize(phrase).joined(separator: " ")] = command }
        }
        self.table = table
    }

    /// Loads `CommandLexicon.json` from the app bundle.
    static func bundled(_ bundle: Bundle = .main) -> CommandParser {
        guard let url = bundle.url(forResource: "CommandLexicon", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let raw = try? JSONDecoder().decode([String: [String]].self, from: data) else {
            return CommandParser(lexicon: [:])
        }
        var lexicon: [VoiceCommand: [String]] = [:]
        for (key, phrases) in raw {
            if let command = VoiceCommand(rawValue: key) { lexicon[command] = phrases }
        }
        return CommandParser(lexicon: lexicon)
    }

    /// Returns the command the transcript stands for, or nil if it should be graded as an answer.
    func parse(_ transcript: String) -> VoiceCommand? {
        var words = Self.normalize(transcript)
        guard !words.isEmpty, words.count <= maxWords + 2 else { return nil }
        while let first = words.first, Self.politeness.contains(first), words.count > 1 { words.removeFirst() }
        while let last = words.last, Self.politeness.contains(last), words.count > 1 { words.removeLast() }
        guard words.count <= maxWords else { return nil }
        return table[words.joined(separator: " ")]
    }

    /// Lowercase words with apostrophes removed and other punctuation dropped.
    static func normalize(_ text: String) -> [String] {
        let lowered = text.lowercased()
            .replacingOccurrences(of: "\u{2019}", with: "")
            .replacingOccurrences(of: "'", with: "")
        let cleaned = lowered.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : " " }
        return String(cleaned).split(separator: " ").map(String.init)
    }
}
