import XCTest
@testable import EarCards

/// Voice deck builder: command replies, free text, and matching a spoken deck name.
final class VoiceBuilderTests: XCTestCase {
    func testCommands() {
        XCTAssertEqual(BuilderReply.parse("New deck."), .newDeck)
        XCTAssertEqual(BuilderReply.parse("Okay, add a card please"), .addCard)
        XCTAssertEqual(BuilderReply.parse("Rename it"), .rename)
        XCTAssertEqual(BuilderReply.parse("Save."), .save)
        XCTAssertEqual(BuilderReply.parse("Redo"), .redo)
        XCTAssertEqual(BuilderReply.parse("Discard"), .discard)
        XCTAssertEqual(BuilderReply.parse("I\u{2019}m done"), .done)
        XCTAssertEqual(BuilderReply.parse("What can I say?"), .help)
    }

    func testSentencesAreText() {
        XCTAssertEqual(BuilderReply.parse("What is the capital of Peru?"), .text("What is the capital of Peru?"))
        XCTAssertEqual(BuilderReply.parse("Lima."), .text("Lima"))
        // A sentence that contains a command word is still text.
        XCTAssertEqual(BuilderReply.parse("When would you save state in a cache?"), .text("When would you save state in a cache?"))
    }

    func testQuestionMark() {
        XCTAssertEqual(BuilderReply.asQuestion("What is the capital of Peru"), "What is the capital of Peru?")
        XCTAssertEqual(BuilderReply.asQuestion("Define the CAP theorem"), "Define the CAP theorem.")
        XCTAssertEqual(BuilderReply.asQuestion("Capital of Peru"), "Capital of Peru")
        XCTAssertEqual(BuilderReply.asQuestion("Is it true?"), "Is it true?")
    }

    func testDeckNameMatching() {
        let names = ["Biology Basics", "Spanish Greetings", "System Design"]
        XCTAssertEqual(BuilderReply.matchDeck("biology basics", among: names), "Biology Basics")
        XCTAssertEqual(BuilderReply.matchDeck("the spanish greetings deck", among: names), "Spanish Greetings")
        XCTAssertEqual(BuilderReply.matchDeck("Biology", among: names), "Biology Basics")
        XCTAssertEqual(BuilderReply.matchDeck("system designs", among: names), "System Design")
        XCTAssertNil(BuilderReply.matchDeck("chemistry", among: names))
    }
}
