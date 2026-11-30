import Foundation
import FoundationModels

/// Last resort judge using Apple's on-device Foundation Models.
///
/// Only runs when the cheaper graders are unsure and `SystemLanguageModel.default` is available
/// (Apple Intelligence devices). Uses guided generation into `LLMVerdict`, so the output is
/// always a well-formed verdict plus one short sentence to speak back.
struct FoundationModelGrader: AnswerGrader {
    func grade(spoken: String, expected: String, alternates: [String]) async -> GradeResult? {
        guard case .available = SystemLanguageModel.default.availability,
              !spoken.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }

        let session = LanguageModelSession(instructions: """
            You grade spoken flashcard answers. The student's answer came from speech recognition, \
            so ignore spelling, homophones and filler words. Mark it correct if it means the same \
            as the expected answer, partial if it is incomplete or only partly right, wrong otherwise. \
            Feedback is one short sentence a teacher would say out loud, and mentions the expected \
            answer unless the student was correct.
            """)
        let accepted = ([expected] + alternates).joined(separator: " | ")
        let prompt = "Expected answer: \(accepted)\nStudent said: \(spoken)"
        do {
            let response = try await session.respond(to: prompt, generating: LLMVerdict.self)
            let verdict: Verdict = switch response.content.judgement {
            case .correct: .correct
            case .partial: .partial
            case .wrong: .wrong
            }
            return GradeResult(verdict: verdict, confidence: 0.75, feedback: response.content.feedback)
        } catch {
            return nil
        }
    }
}

@Generable
struct LLMVerdict {
    @Generable
    enum Judgement {
        case correct
        case partial
        case wrong
    }

    @Guide(description: "Whether the spoken answer matches the expected answer")
    var judgement: Judgement
    @Guide(description: "One short spoken sentence of feedback")
    var feedback: String
}
