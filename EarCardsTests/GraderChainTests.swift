import XCTest
@testable import EarCards

/// Grading: exact, alternate, misheard and paraphrased answers.
final class GraderChainTests: XCTestCase {
    func testEmptyChainGradesWrong() async {
        let chain = GraderChain(graders: [])
        let result = await chain.grade(spoken: "anything", expected: "mitochondria", alternates: [])
        XCTAssertEqual(result.verdict, .wrong)
    }
}
