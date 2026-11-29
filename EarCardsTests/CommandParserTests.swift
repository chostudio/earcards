import XCTest
@testable import EarCards

/// Command parsing: real commands are recognized, answers that contain command words are not.
final class CommandParserTests: XCTestCase {
    func testPlaceholder() throws {
        // TODO: "next" -> .next, "go back" -> .back, "the next of kin" -> nil.
    }
}
