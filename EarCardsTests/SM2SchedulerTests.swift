import XCTest
@testable import EarCards

/// SM-2: intervals 1, 6, then interval times ease; "again" resets repetitions.
final class SM2SchedulerTests: XCTestCase {
    private let scheduler = SM2Scheduler()
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testCanonicalSequence() {
        var state = SRSState()
        state = scheduler.schedule(state, grade: .good, now: now)
        XCTAssertEqual(state.intervalDays, 1)
        state = scheduler.schedule(state, grade: .good, now: now)
        XCTAssertEqual(state.intervalDays, 6)
        state = scheduler.schedule(state, grade: .good, now: now)
        XCTAssertEqual(state.intervalDays, 15) // 6 * 2.5
        XCTAssertEqual(state.repetitions, 3)
        XCTAssertEqual(state.easeFactor, 2.5, accuracy: 1e-9)
    }

    func testAgainResets() {
        var state = SRSState(easeFactor: 2.5, intervalDays: 15, repetitions: 3, dueDate: now)
        state = scheduler.schedule(state, grade: .again, now: now)
        XCTAssertEqual(state.repetitions, 0)
        XCTAssertEqual(state.intervalDays, 1)
        XCTAssertEqual(state.easeFactor, 1.7, accuracy: 1e-9)
    }

    func testEaseFloor() {
        var state = SRSState()
        for _ in 0..<10 { state = scheduler.schedule(state, grade: .again, now: now) }
        XCTAssertEqual(state.easeFactor, 1.3, accuracy: 1e-9)
    }

    func testEasyRaisesEase() {
        let state = scheduler.schedule(SRSState(), grade: .easy, now: now)
        XCTAssertEqual(state.easeFactor, 2.6, accuracy: 1e-9)
    }

    func testDueDate() {
        let state = scheduler.schedule(SRSState(), grade: .good, now: now)
        XCTAssertEqual(state.dueDate.timeIntervalSince(now), 86_400, accuracy: 3_600)
    }
}
