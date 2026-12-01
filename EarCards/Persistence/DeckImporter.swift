import Foundation
import SwiftData

/// Imports decks from bundled sample JSON and from Quizlet-style exports (term and definition
/// separated by a tab or comma, one card per line; alternates separated by " / " or ";").
struct DeckImporter {
    struct DeckFile: Codable {
        struct CardFile: Codable {
            var front: String
            var back: String
            var alternates: [String]?
            var keyPoints: [String]?
        }
        var name: String
        var language: String
        var answerLanguage: String?
        /// "recall" (default) or "explain".
        var grading: String?
        var cards: [CardFile]
    }

    func decodeSample(_ data: Data) throws -> DeckFile {
        try JSONDecoder().decode(DeckFile.self, from: data)
    }

    /// Parses pasted text such as Quizlet's "Export" output.
    func parseDelimited(_ text: String, name: String, language: String = "en-US") -> DeckFile {
        let lines = text.split(whereSeparator: \.isNewline).map(String.init)
        let delimiter: Character = lines.contains { $0.contains("\t") } ? "\t" : ","
        var cards: [DeckFile.CardFile] = []
        for line in lines {
            guard let split = line.firstIndex(of: delimiter) else { continue }
            let front = Self.unquote(String(line[..<split]))
            let backField = Self.unquote(String(line[line.index(after: split)...]))
            let answers = backField
                .components(separatedBy: CharacterSet(charactersIn: ";/"))
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            guard !front.isEmpty, let back = answers.first else { continue }
            cards.append(.init(front: front, back: back, alternates: Array(answers.dropFirst())))
        }
        return DeckFile(name: name, language: language, answerLanguage: nil, grading: nil, cards: cards)
    }

    /// Inserts a parsed deck into SwiftData.
    @MainActor
    @discardableResult
    func insert(_ file: DeckFile, into context: ModelContext) -> Deck {
        let style = file.grading.flatMap(GradingStyle.init(rawValue:)) ?? .recall
        let deck = Deck(name: file.name, language: file.language, answerLanguage: file.answerLanguage, gradingStyle: style)
        context.insert(deck)
        for cardFile in file.cards {
            let card = Card(front: cardFile.front, back: cardFile.back, alternates: cardFile.alternates ?? [],
                            keyPoints: cardFile.keyPoints ?? [])
            card.deck = deck
            context.insert(card)
        }
        try? context.save()
        return deck
    }

    /// Loads each bundled sample deck (JSON files that decode as decks) once. Decks added in a
    /// later version still arrive on existing installs; a sample the user deleted stays deleted.
    @MainActor
    func loadSamples(into context: ModelContext, bundle: Bundle = .main, defaults: UserDefaults = .standard) {
        let key = "loadedSampleDecks"
        var loaded = Set(defaults.stringArray(forKey: key) ?? [])
        let existing = Set((try? context.fetch(FetchDescriptor<Deck>()))?.map(\.name) ?? [])
        let urls = bundle.urls(forResourcesWithExtension: "json", subdirectory: nil) ?? []
        for url in urls.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            guard let data = try? Data(contentsOf: url), let file = try? decodeSample(data) else { continue }
            guard !loaded.contains(file.name) else { continue }
            if !existing.contains(file.name) { insert(file, into: context) }
            loaded.insert(file.name)
        }
        defaults.set(Array(loaded).sorted(), forKey: key)
    }

    private static func unquote(_ field: String) -> String {
        var value = field.trimmingCharacters(in: .whitespaces)
        if value.hasPrefix("\""), value.hasSuffix("\""), value.count >= 2 {
            value = String(value.dropFirst().dropLast()).replacingOccurrences(of: "\"\"", with: "\"")
        }
        return value
    }
}
