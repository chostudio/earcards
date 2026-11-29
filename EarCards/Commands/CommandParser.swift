import Foundation

/// Turns a transcript into a `VoiceCommand` when it is one, using the phrases in
/// `CommandLexicon.json`. Anything that does not match is treated as an answer.
///
/// Matching is on the normalized transcript and favors whole-utterance matches, so an answer that
/// merely contains "next" (for example "the next of kin") is not taken as a command.
struct CommandParser: Sendable {
    /// Phrase lists per command, loaded from the bundled lexicon.
    var lexicon: [VoiceCommand: [String]]

    init(lexicon: [VoiceCommand: [String]]) {
        self.lexicon = lexicon
    }

    /// Returns the command the transcript stands for, or nil if it should be graded as an answer.
    func parse(_ transcript: String) -> VoiceCommand? {
        // TODO: normalize, exact phrase match, then short-utterance prefix/suffix matches.
        nil
    }
}
