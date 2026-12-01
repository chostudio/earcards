import XCTest

/// Walks through every screen and saves a screenshot of each, for visual review.
/// Set TEST_RUNNER_SCREENSHOT_DIR to choose where the PNGs go.
final class ScreenTourTests: XCTestCase {
    private var dir: String { ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] ?? NSTemporaryDirectory() }

    private func snap(_ name: String) {
        let png = XCUIScreen.main.screenshot().pngRepresentation
        try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("earcards-\(name).png"))
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testTour() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "NO"]
        app.launch()
        XCTAssertTrue(app.buttons["getStarted"].waitForExistence(timeout: 10))
        sleep(1)
        snap("0-welcome")
        app.swipeUp()
        snap("0-welcome-commands")
        app.buttons["getStarted"].tap()
        XCTAssertTrue(app.buttons["startReview"].waitForExistence(timeout: 10))
        sleep(1)
        snap("1-home")

        app.buttons["decks"].tap()
        sleep(1)
        snap("2-decks")
        app.buttons["newDeck"].tap()
        sleep(1)
        snap("2a-new-deck")
        app.buttons["Cancel"].tap()
        app.staticTexts["System Design"].firstMatch.tap()
        sleep(1)
        snap("2b-explain-deck")
        app.buttons["renameDeck"].tap()
        sleep(1)
        snap("2c-rename")
        app.buttons["Cancel"].tap()
        app.buttons["addCard"].tap()
        sleep(1)
        snap("2d-add-card")
        app.buttons["Cancel"].tap()
        app.buttons["addByVoice"].tap()
        sleep(6)
        snap("2e-voice-builder")
        app.buttons["stopVoiceBuilder"].tap()
        sleep(1)
        app.navigationBars.buttons.firstMatch.tap()
        sleep(1)
        app.staticTexts["Biology Basics"].firstMatch.tap()
        sleep(1)
        snap("3-deck-detail")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Import"].tap()
        sleep(1)
        snap("4-import")
        app.buttons["Cancel"].tap()
        app.navigationBars.buttons.firstMatch.tap()

        app.buttons["settings"].tap()
        sleep(1)
        snap("5-settings")
        app.navigationBars.buttons.firstMatch.tap()

        app.buttons["startReview"].tap()
        sleep(6)
        snap("6-session")
        sleep(12)
        snap("7-session-later")
    }
}
