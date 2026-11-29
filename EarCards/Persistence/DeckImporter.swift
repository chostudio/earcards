import Foundation

/// Imports decks from bundled sample JSON and from Quizlet-style exports (term and definition
/// separated by a tab or comma, one card per line; alternates separated by " / ").
struct DeckImporter {
    struct DeckFile: Codable {
        struct CardFile: Codable {
            var front: String
            var back: String
            var alternates: [String]?
        }
        var name: String
        var language: String
        var cards: [CardFile]
    }

    func decodeSample(_ data: Data) throws -> DeckFile {
        try JSONDecoder().decode(DeckFile.self, from: data)
    }

    func parseDelimited(_ text: String, name: String) -> DeckFile {
        // TODO: detect tab vs comma, split lines, handle quoted fields.
        DeckFile(name: name, language: "en-US", cards: [])
    }
}
