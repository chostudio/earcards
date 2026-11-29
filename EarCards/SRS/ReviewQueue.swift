import Foundation

/// The ordered list of cards for one session: due cards first (oldest due first), then up to
/// `newCardLimit` unseen cards. Supports moving back, replaying and looping one card.
struct ReviewQueue: Sendable {
    private(set) var cardIDs: [UUID]
    private(set) var position = 0

    init(cardIDs: [UUID]) {
        self.cardIDs = cardIDs
    }

    var current: UUID? { cardIDs.indices.contains(position) ? cardIDs[position] : nil }
    var remaining: Int { max(cardIDs.count - position, 0) }

    mutating func advance() { position += 1 }
    mutating func goBack() { position = max(position - 1, 0) }
}
