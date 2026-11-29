import Foundation

/// Last resort judge using Apple's on-device Foundation Models.
///
/// Only runs when the cheaper graders are unsure and `SystemLanguageModel.default` is available
/// (Apple Intelligence devices). Uses guided generation into a `@Generable` verdict struct with a
/// one-sentence spoken feedback line.
struct FoundationModelGrader: AnswerGrader {
    func grade(spoken: String, expected: String, alternates: [String]) async -> GradeResult? {
        // TODO: LanguageModelSession(instructions:), respond(to:generating: LLMVerdict.self).
        nil
    }
}
