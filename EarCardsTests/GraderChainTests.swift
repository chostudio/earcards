import XCTest
@testable import EarCards

/// Grading: exact, alternate, hedged, misheard and wrong answers.
final class GraderChainTests: XCTestCase {
    private let chain = GraderChain.offlineBasic

    private func verdict(_ spoken: String, _ expected: String, _ alternates: [String] = []) async -> Verdict {
        await chain.grade(spoken: spoken, expected: expected, alternates: alternates).verdict
    }

    func testEmptyChainGradesWrong() async {
        let result = await GraderChain(graders: []).grade(spoken: "anything", expected: "mitochondria", alternates: [])
        XCTAssertEqual(result.verdict, .wrong)
    }

    func testExactAndArticles() async {
        let v1 = await verdict("Mitochondria", "mitochondria")
        let v2 = await verdict("the mitochondria", "mitochondria")
        XCTAssertEqual(v1, .correct)
        XCTAssertEqual(v2, .correct)
    }

    func testAlternatesAndNumbers() async {
        let v1 = await verdict("CO2", "carbon dioxide", ["CO2"])
        let v2 = await verdict("co two", "carbon dioxide", ["CO2"])
        let v3 = await verdict("1945", "nineteen forty-five")
        XCTAssertEqual(v1, .correct)
        XCTAssertEqual(v2, .correct)
        XCTAssertEqual(v3, .correct)
    }

    func testDiacritics() async {
        let v = await verdict("adios", "adiós")
        XCTAssertEqual(v, .correct)
    }

    func testHedgedAnswer() async {
        let v = await verdict("um I think it's photosynthesis", "photosynthesis")
        XCTAssertEqual(v, .correct)
    }

    func testNegationIsNotCorrect() async {
        let v = await verdict("not photosynthesis", "photosynthesis")
        XCTAssertNotEqual(v, .correct)
    }

    func testSplitWord() async {
        let v = await verdict("photo synthesis", "photosynthesis")
        XCTAssertEqual(v, .correct)
    }

    func testMishearing() async {
        let v = await verdict("my toe condria", "mitochondria")
        XCTAssertEqual(v, .correct)
    }

    func testWrongAndSilence() async {
        let v1 = await verdict("nucleus", "mitochondria")
        let v2 = await verdict("", "mitochondria")
        XCTAssertEqual(v1, .wrong)
        XCTAssertEqual(v2, .wrong)
    }

    func testMetaphoneHomophones() {
        XCTAssertEqual(Metaphone.encode("there"), Metaphone.encode("their"))
        XCTAssertEqual(Metaphone.encode("night"), Metaphone.encode("nite"))
        XCTAssertEqual(Metaphone.encode("phone"), Metaphone.encode("fone"))
    }

    func testNormalizer() {
        let n = TextNormalizer()
        XCTAssertEqual(n.normalize("It's the Cell's job!"), "it is cells job")
        XCTAssertEqual(n.normalize("21"), "twenty one")
    }
}
