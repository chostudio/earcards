import XCTest
@testable import EarCards

/// Queue order: due first, then new; missed cards come back once.
final class ReviewQueueTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testDueBeforeNew() {
        let newCard = QueueEntry(id: UUID(), srs: SRSState())
        let overdue = QueueEntry(id: UUID(), srs: SRSState(intervalDays: 1, repetitions: 1, dueDate: now.addingTimeInterval(-86_400)))
        let notDue = QueueEntry(id: UUID(), srs: SRSState(intervalDays: 6, repetitions: 2, dueDate: now.addingTimeInterval(86_400)))
        let queue = ReviewQueue.build(from: [newCard, notDue, overdue], now: now)
        XCTAssertEqual(queue.cardIDs, [overdue.id, newCard.id])
    }

    func testPracticeAheadWhenNothingDue() {
        let later = QueueEntry(id: UUID(), srs: SRSState(intervalDays: 6, repetitions: 2, dueDate: now.addingTimeInterval(86_400 * 5)))
        let sooner = QueueEntry(id: UUID(), srs: SRSState(intervalDays: 1, repetitions: 1, dueDate: now.addingTimeInterval(86_400)))
        XCTAssertEqual(ReviewQueue.build(from: [later, sooner], now: now).cardIDs, [sooner.id, later.id])
    }

    func testRequeueOnce() {
        let ids = (0..<5).map { _ in UUID() }
        var queue = ReviewQueue(cardIDs: ids)
        queue.requeueCurrent()
        queue.requeueCurrent()
        XCTAssertEqual(queue.cardIDs.count, 6)
        XCTAssertEqual(queue.cardIDs[4], ids[0])
    }
}
