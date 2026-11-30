import XCTest
@testable import EarCards

/// Command parsing: real commands are recognized, answers that contain command words are not.
final class CommandParserTests: XCTestCase {
    private let parser = CommandParser(lexicon: [
        .next: ["next", "skip", "go forward"],
        .back: ["back", "go back", "previous"],
        .replay: ["replay", "say that again"],
        .loopOn: ["loop", "loop on"],
        .loopOff: ["loop off"],
        .reveal: ["i don't know"],
        .remaining: ["how many left"],
    ])

    func testSimpleCommands() {
        XCTAssertEqual(parser.parse("Next"), .next)
        XCTAssertEqual(parser.parse("go back."), .back)
        XCTAssertEqual(parser.parse("Say that again?"), .replay)
    }

    func testPolitenessIsIgnored() {
        XCTAssertEqual(parser.parse("okay next please"), .next)
        XCTAssertEqual(parser.parse("um, replay"), .replay)
    }

    func testApostrophesAndCurlyQuotes() {
        XCTAssertEqual(parser.parse("I don\u{2019}t know"), .reveal)
        XCTAssertEqual(parser.parse("i dont know"), .reveal)
    }

    func testLongestPhraseWins() {
        XCTAssertEqual(parser.parse("loop off"), .loopOff)
        XCTAssertEqual(parser.parse("loop"), .loopOn)
    }

    func testAnswersAreNotCommands() {
        XCTAssertNil(parser.parse("next of kin"))
        XCTAssertNil(parser.parse("the mitochondria"))
        XCTAssertNil(parser.parse(""))
        XCTAssertNil(parser.parse("I think the answer is to go back to the start of the war"))
    }
}
