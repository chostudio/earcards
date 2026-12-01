import Foundation
import FoundationModels

/// Grades answers given in the user's own words (definitions, design trade-offs, bug fixes).
///
/// With Apple Intelligence, the on-device model compares the explanation with the model answer
/// and the card's key points, judging ideas rather than wording. Without it, a key-point
/// coverage check stands in: each key point counts as covered when most of its content words
/// (matched by stem) appear in what the user said.
struct ExplanationGrader: Sendable {
    var normalizer = TextNormalizer()
    /// Set false in tests to force the offline coverage check.
    var useModel = true

    struct Card: Sendable {
        var question: String
        var answer: String
        var keyPoints: [String]
    }

    /// The verdict plus the full sentence to speak back (which includes the answer when the
    /// user missed something).
    func grade(_ card: Card, spoken: String) async -> GradeResult {
        let said = spoken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !said.isEmpty else {
            return GradeResult(verdict: .wrong, confidence: 1, feedback: "I didn't hear an answer. \(card.answer)")
        }
        if useModel, case .available = SystemLanguageModel.default.availability,
           let result = await modelGrade(card, spoken: said) {
            return result
        }
        return coverageGrade(card, spoken: said)
    }

    // MARK: On-device model

    static let holisticInstructions = """
        You grade spoken answers to study flashcards about software engineering. The student \
        answers out loud in their own words, and the text comes from speech recognition, so \
        ignore spelling, grammar, filler words and misheard technical terms that sound right. \
        Judge the ideas, not the wording. \
        Naming a concept or \
        a tool is not the same as explaining it: if the key point is about how it works, why, or \
        how to fix something, the student must say that. For bugs, saying what is wrong without \
        saying how to fix it misses the fix. \
        correct: the core idea and most key points are explained and nothing said is wrong; the \
        student does not need every detail or the same examples. \
        partial: the core idea is there but an important key point is missed, or one claim is wrong. \
        wrong: the core idea is missing or wrong, the answer is about something else, or the \
        student says they don't know.
        """

    static let instructions = """
        You check one idea in a student's spoken answer to a software engineering flashcard. \
        The text comes from speech recognition, so ignore spelling, grammar, filler words and \
        misheard technical terms that sound right. Judge meaning, not wording: the student may \
        use their own words or different examples. \
        stated: the student's own words actually say this idea. \
        contradicted: the student says something that conflicts with this idea. \
        missing: the student does not say it. Do not give credit for what an expert would infer \
        from a short answer: naming a tool without saying what it does or why is missing for \
        ideas about what it does or why.
        """

    /// Measured on 135 test answers across both explain decks (good, partial, wrong for every
    /// card): the whole-answer judgement passed 45/45 good answers and never passed a wrong one,
    /// but gave full credit to one-liners. Per-key-point checks alone failed 10 good answers, so
    /// they are only used to name what was missed. Answers under six words are capped at partial.
    private func modelGrade(_ card: Card, spoken: String) async -> GradeResult? {
        let points = card.keyPoints.isEmpty ? [card.answer] : card.keyPoints
        var verdict: Verdict
        var missed: [String] = []
        do {
            let session = LanguageModelSession(instructions: Self.holisticInstructions)
            var prompt = "Question: \(card.question)\nModel answer: \(card.answer)\nKey points:\n"
            prompt += points.map { "- \($0)" }.joined(separator: "\n")
            prompt += "\nStudent said: \(spoken)"
            let response = try await session.respond(to: prompt, generating: HolisticVerdict.self,
                                                     options: GenerationOptions(temperature: 0))
            verdict = switch response.content.judgement {
            case .correct: .correct
            case .partial: .partial
            case .wrong: .wrong
            }
        } catch {
            return nil
        }
        if verdict == .correct, normalizer.tokens(spoken).count < Self.minimumExplanationWords { verdict = .partial }

        var missing = missed
        if verdict == .partial, missing.isEmpty {
            missing = await missingPoints(card, points: points, spoken: spoken)
        }
        return GradeResult(verdict: verdict, confidence: 0.8,
                           feedback: spokenFeedback(verdict, card: card, missing: missing))
    }

    static let minimumExplanationWords = 6

    /// Which key points the answer leaves out, one model call per point. A point only counts as
    /// said if the model agrees and at least one of its content words (by stem) was spoken.
    private func missingPoints(_ card: Card, points: [String], spoken: String) async -> [String] {
        let saidStems = Set(contentWords(spoken).map(Self.stem))
        var missing: [String] = []
        for point in points {
            let words = contentWords(point).map(Self.stem)
            guard words.contains(where: saidStems.contains) else { missing.append(point); continue }
            let session = LanguageModelSession(instructions: Self.instructions)
            let prompt = "Flashcard question: \(card.question)\nIdea to check: \(point)\nStudent said: \(spoken)"
            if let response = try? await session.respond(to: prompt, generating: PointCheck.self,
                                                         options: GenerationOptions(temperature: 0)),
               response.content.state != .stated {
                missing.append(point)
            }
        }
        if ProcessInfo.processInfo.environment["EXPLAIN_DEBUG"] == "1" { print("   missing: \(missing)") }
        return missing
    }

    // MARK: Offline coverage check

    func coverageGrade(_ card: Card, spoken: String) -> GradeResult {
        let points = card.keyPoints.isEmpty ? [card.answer] : card.keyPoints
        let saidStems = Set(contentWords(spoken).map(Self.stem))
        var missing: [String] = []
        var covered = 0
        for point in points {
            let words = contentWords(point).map(Self.stem)
            guard !words.isEmpty else { covered += 1; continue }
            let hits = words.filter(saidStems.contains).count
            if Double(hits) / Double(words.count) >= 0.3 { covered += 1 } else { missing.append(point) }
        }
        let coverage = Double(covered) / Double(points.count)
        let verdict: Verdict = coverage >= 0.6 ? .correct : coverage >= 0.3 ? .partial : .wrong
        return GradeResult(verdict: verdict, confidence: 0.6,
                           feedback: spokenFeedback(verdict, card: card, missing: missing))
    }

    private static let stopWords: Set<String> = [
        "the", "a", "an", "and", "or", "but", "of", "to", "in", "on", "for", "with", "is", "are", "be",
        "it", "its", "that", "this", "as", "at", "by", "from", "you", "your", "can", "when", "into",
        "so", "if", "than", "then", "one", "only", "not", "all", "any", "each", "use", "uses", "using",
    ]

    private func contentWords(_ text: String) -> [String] {
        normalizer.tokens(text).filter { $0.count > 2 && !Self.stopWords.contains($0) }
    }

    /// Crude stem: drop a plural "s", then keep the first five letters, so "reads" matches
    /// "read" and "replicas" matches "replication".
    private static func stem(_ word: String) -> String {
        var base = Substring(word)
        if base.count > 3, base.hasSuffix("s"), !base.hasSuffix("ss") { base = base.dropLast() }
        return String(base.prefix(5))
    }

    // MARK: Feedback

    private func spokenFeedback(_ verdict: Verdict, card: Card, missing: [String]) -> String {
        switch verdict {
        case .correct:
            // The model is lenient with incomplete answers, so the key points are always read
            // back: the user can check themselves and say "mark hard".
            guard !card.keyPoints.isEmpty else { return "Correct." }
            return "Correct. Key points: \(card.keyPoints.joined(separator: "; "))."
        case .partial:
            if missing.isEmpty { return "Partly right. The full answer: \(card.answer)" }
            return "Partly right. You missed: \(missing.joined(separator: "; "))."
        case .wrong:
            return "Not quite. \(card.answer)"
        }
    }
}

@Generable
struct HolisticVerdict {
    @Generable
    enum Judgement {
        case correct
        case partial
        case wrong
    }

    @Guide(description: "How well the spoken explanation covers the model answer")
    var judgement: Judgement
}

@Generable
struct PointCheck {
    @Generable
    enum State {
        case stated
        case contradicted
        case missing
    }

    @Guide(description: "Whether the student's answer states, contradicts, or leaves out the idea")
    var state: State
}
