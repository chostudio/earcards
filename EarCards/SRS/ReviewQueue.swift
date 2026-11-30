import Foundation

/// A card as the queue sees it: just what is needed to order a session.
struct QueueEntry: Sendable, Equatable {
    var id: UUID
    var srs: SRSState
}

/// The ordered list of cards for one session.
///
/// Due cards come first (most overdue first), then up to `newCardLimit` unseen cards. If nothing
/// is due and nothing is new, the session practices ahead with the soonest-due cards, so a
/// session always has something to do. Cards answered wrong are re-queued once, a few cards later.
struct ReviewQueue: Sendable {
    private(set) var cardIDs: [UUID]
    private(set) var position = 0
    private var requeued: Set<UUID> = []

    /// How far back in the queue a missed card is re-inserted.
    var requeueGap = 3

    init(cardIDs: [UUID]) {
        self.cardIDs = cardIDs
    }

    static func build(from entries: [QueueEntry], now: Date = .now, newCardLimit: Int = 10, sessionLimit: Int = 20) -> ReviewQueue {
        let due = entries.filter { !$0.srs.isNew && $0.srs.dueDate <= now }.sorted { $0.srs.dueDate < $1.srs.dueDate }
        let new = entries.filter(\.srs.isNew).prefix(newCardLimit)
        var ids = (due.map(\.id) + new.map(\.id))
        if ids.isEmpty {
            ids = entries.sorted { $0.srs.dueDate < $1.srs.dueDate }.map(\.id)
        }
        return ReviewQueue(cardIDs: Array(ids.prefix(sessionLimit)))
    }

    var current: UUID? { cardIDs.indices.contains(position) ? cardIDs[position] : nil }
    var remaining: Int { max(cardIDs.count - position, 0) }
    var isFinished: Bool { position >= cardIDs.count }

    mutating func advance() { position = min(position + 1, cardIDs.count) }
    mutating func goBack() { position = max(position - 1, 0) }

    /// Puts the current card back into the session once, `requeueGap` cards later.
    mutating func requeueCurrent() {
        guard let id = current, !requeued.contains(id) else { return }
        requeued.insert(id)
        let index = min(position + 1 + requeueGap, cardIDs.count)
        cardIDs.insert(id, at: index)
    }
}
