import XCTest
@testable import EarCards

/// The offline key-point coverage check used when Apple Intelligence is not available.
final class ExplanationGraderTests: XCTestCase {
    private let grader = ExplanationGrader(useModel: false)
    private let card = ExplanationGrader.Card(
        question: "When would you add read replicas?",
        answer: "When reads far outnumber writes: replicas serve reads, the primary takes writes, and reads can be stale.",
        keyPoints: ["read heavy workload", "replicas serve reads, the primary handles writes", "replication lag means reads can be stale"])

    func testFullExplanationIsCorrect() async {
        let result = await grader.grade(card, spoken: "When the workload is read heavy, the replicas handle reads and the primary handles writes, though reads may be stale because of lag")
        XCTAssertEqual(result.verdict, .correct)
        XCTAssertTrue(result.feedback?.hasPrefix("Correct. Key points:") == true)
    }

    func testOnePointIsPartialAndNamesWhatWasMissed() async {
        let result = await grader.grade(card, spoken: "when there are lots of reads")
        XCTAssertEqual(result.verdict, .partial)
        XCTAssertTrue(result.feedback?.contains("You missed") == true)
    }

    func testUnrelatedIsWrong() async {
        let result = await grader.grade(card, spoken: "to encrypt the backups")
        XCTAssertEqual(result.verdict, .wrong)
    }

    func testSilenceIsWrong() async {
        let result = await grader.grade(card, spoken: "  ")
        XCTAssertEqual(result.verdict, .wrong)
    }
}
