import Foundation

/// The single source of the "how to use EarCards" text: shown on the welcome screen, read
/// aloud there, and spoken in a session when the user says "help".
enum HowToUse {
    struct CommandHelp: Identifiable, Sendable {
        let phrase: String
        let meaning: String
        var id: String { phrase }
    }

    static let steps: [(title: String, detail: String)] = [
        ("Tap Start Review",
         "The whole top of the screen is the button. EarCards reads each card out loud."),
        ("Say your answer",
         "Just talk after the question. You can interrupt the app at any time. It tells you if you were right and moves on."),
        ("Put your phone away",
         "Pocket mode keeps the review going with the screen off. AirPods buttons work too: press to pause, double press for next."),
    ]

    static let commands: [CommandHelp] = [
        .init(phrase: "Next", meaning: "Skip to the next card"),
        .init(phrase: "Back", meaning: "Go to the previous card"),
        .init(phrase: "Replay", meaning: "Hear the card again"),
        .init(phrase: "Loop", meaning: "Keep repeating this card; \"loop off\" to stop"),
        .init(phrase: "I don't know", meaning: "Hear the answer"),
        .init(phrase: "Slower / Faster", meaning: "Change the reading speed"),
        .init(phrase: "Mark hard / Mark easy", meaning: "Change how soon the card comes back"),
        .init(phrase: "How many left", meaning: "Hear how many cards remain"),
        .init(phrase: "Pause / Resume", meaning: "Take a break"),
        .init(phrase: "Stop", meaning: "End the review"),
        .init(phrase: "Help", meaning: "Hear this list during a review"),
    ]

    /// Short version spoken mid-session for the "help" command.
    static let spokenCommandList =
        "You can say: next, back, replay, loop, I don't know, slower, faster, mark hard, mark easy, how many left, pause, or stop. Or just say your answer."

    /// Full version read aloud on the welcome screen.
    static var spokenWelcome: String {
        let stepText = steps.enumerated()
            .map { "Step \($0.offset + 1). \($0.element.title). \($0.element.detail)" }
            .joined(separator: " ")
        return "Welcome to EarCards, flashcards you can study by ear. \(stepText) \(spokenCommandList) Say help any time during a review to hear the commands again. Five sample decks are ready, including System Design and Common Bugs, where you explain answers in your own words. To make your own deck, open Decks and tap Build decks by voice. Tap Get started when you're ready."
    }
}
