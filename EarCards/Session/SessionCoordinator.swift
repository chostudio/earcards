import Foundation
import SwiftData
import os

let sessionLog = Logger(subsystem: "com.chostudio.earcards", category: "session")

/// Drives one review session: owns the state machine and connects audio, speech, input,
/// commands, grading and scheduling.
///
/// Flow: speakingPrompt -> listeningForAnswer -> grading -> speakingFeedback -> next card.
/// Every utterance first goes through `CommandParser`; non-commands heard while a card is being
/// read or awaited are graded as answers. When the user starts talking, speech output stops
/// immediately (barge-in).
@MainActor
@Observable
final class SessionCoordinator {
    private(set) var state: SessionState = .idle
    private(set) var isLooping = false
    private(set) var currentPrompt = ""
    private(set) var lastHeard = ""
    private(set) var lastFeedback = ""
    private(set) var correctCount = 0
    private(set) var reviewedCount = 0
    private(set) var errorMessage: String?
    /// What the session is doing while it starts up (shown under "Starting").
    private(set) var startupDetail = ""
    var remaining: Int { queue.remaining }

    /// Non-nil in hold-to-talk mode, so the session screen can forward touches.
    private(set) var pushToTalk: PushToTalkInput?

    @ObservationIgnored private let settings: AppState
    @ObservationIgnored private let modelContext: ModelContext
    @ObservationIgnored private let audioSession = AudioSessionManager()
    @ObservationIgnored private let hub: AudioEngineHub
    @ObservationIgnored private let speaker: Speaker
    @ObservationIgnored private let earcons: EarconPlayer
    @ObservationIgnored private let parser = CommandParser.bundled()
    @ObservationIgnored private let chain = GraderChain.standard
    @ObservationIgnored private let explainer = ExplanationGrader()
    @ObservationIgnored private let scheduler = SM2Scheduler()
    @ObservationIgnored private let normalizer = TextNormalizer()
    @ObservationIgnored private let pocket = PocketModeController()
    @ObservationIgnored private let remote = RemoteCommandController()
    @ObservationIgnored private var input: (any InputController)?
    @ObservationIgnored private var cards: [UUID: Card] = [:]
    @ObservationIgnored private var queue = ReviewQueue(cardIDs: [])
    @ObservationIgnored private var flow: Task<Void, Never>?
    @ObservationIgnored private var lastReview: (card: Card, previous: SRSState, log: ReviewLog)?
    @ObservationIgnored private var gradedWhileLooping: Set<UUID> = []
    @ObservationIgnored private var tornDown = false
    /// One recognizer per answer language, created on first use.
    @ObservationIgnored private var transcribers: [String: any Transcriber] = [:]

    init(settings: AppState, modelContext: ModelContext) {
        self.settings = settings
        self.modelContext = modelContext
        let hub = AudioEngineHub()
        self.hub = hub
        self.speaker = Speaker(hub: hub)
        self.earcons = EarconPlayer(hub: hub)
    }

    // MARK: Lifecycle

    /// Starts reviewing the given cards (due first, then new).
    func start(cards available: [Card]) async {
        guard state == .idle else { return }
        cards = Dictionary(available.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        queue = ReviewQueue.build(from: available.map { QueueEntry(id: $0.id, srs: $0.srs) })

        sessionLog.info("start: requesting microphone")
        startupDetail = "Asking for the microphone…"
        guard await audioSession.requestMicrophonePermission() else {
            fail("EarCards needs the microphone to hear your answers. Turn it on in Settings.")
            return
        }
        do {
            try audioSession.configure()
            try hub.start(voiceProcessing: true)
        } catch {
            fail("Could not start audio: \(error.localizedDescription)")
            return
        }

        sessionLog.info("start: audio running")
        startupDetail = "Loading speech recognition…"
        let language = available.first?.deck?.recognitionLanguage ?? "en-US"
        guard let transcriber = await transcriber(for: language, kind: Self.recognizerKind(for: available.first)) else {
            fail("Speech recognition is not available. Check Settings, Privacy, Speech Recognition.")
            return
        }

        sessionLog.info("start: transcriber ready")
        let input: any InputController
        switch settings.inputMode {
        case .pushToTalk:
            let ptt = PushToTalkInput(hub: hub, transcriber: transcriber)
            pushToTalk = ptt
            input = ptt
        case .alwaysListening:
            input = AlwaysListeningInput(hub: hub, transcriber: transcriber)
        }
        input.contextualStrings = available.flatMap { [$0.back] + $0.alternates } + parser.phrases
        input.onSpeechStart = { [weak self] in self?.bargeIn() }
        input.onUtterance = { [weak self] utterance in
            Task { await self?.handleUtterance(utterance.transcript) }
        }
        self.input = input
        do { try await input.activate() } catch {
            fail("Could not start listening.")
            return
        }

        sessionLog.info("start: input active")
        if settings.pocketModeEnabled { pocket.enable() }
        remote.onCommand = { [weak self] command in Task { await self?.handle(command) } }
        remote.activate()
        audioSession.onInterruptionBegan = { [weak self] in self?.interrupted() }
        audioSession.onInterruptionEnded = { [weak self] resume in self?.interruptionEnded(resume: resume) }

        if queue.isFinished {
            await say("There are no cards to review yet. Add a deck first.")
            finish(announce: false)
            return
        }
        let count = queue.remaining
        sessionLog.info("start: speaking intro, \(count) cards")
        startupDetail = ""
        flow = Task {
            let explains = available.contains { $0.deck?.gradingStyle == .explain }
            let tip = explains ? " Explain answers in your own words; I'll wait for a two second pause." : ""
            await say("\(count) \(count == 1 ? "card" : "cards"). Say next, back, replay, or stop at any time.\(tip)")
            guard !Task.isCancelled else { return }
            presentCurrent()
        }
    }

    /// Ends the session right away (the End button) and releases audio.
    func stop() {
        flow?.cancel()
        speaker.stop()
        state = .finished
        Task { await teardown() }
    }

    // MARK: Card flow

    private func presentCurrent() {
        flow?.cancel()
        speaker.stop()
        guard let id = queue.current, let card = cards[id] else {
            finish(announce: true)
            return
        }
        currentPrompt = card.front
        lastFeedback = ""
        state = .speakingPrompt(cardID: id)
        remote.updateNowPlaying(deckName: card.deck?.name ?? "EarCards",
                                cardIndex: queue.position + 1,
                                cardCount: queue.cardIDs.count)
        flow = Task {
            await useRecognizer(for: card)
            await speak(card.front, card: card)
            guard !Task.isCancelled, state == .speakingPrompt(cardID: id) else { return }
            startListening(id)
        }
    }

    /// Switches recognition to the card's answer language (for example Spanish answers), and to
    /// the long-form recognizer with more patience for explain decks.
    private func useRecognizer(for card: Card) async {
        let language = card.deck?.recognitionLanguage ?? "en-US"
        (input as? AlwaysListeningInput)?.setLongAnswers(card.deck?.gradingStyle == .explain)
        guard let input, let transcriber = await transcriber(for: language, kind: Self.recognizerKind(for: card)),
              input.transcriber !== transcriber else { return }
        input.transcriber = transcriber
    }

    /// Short answers and commands: dictation biased toward the deck's answers. Explanations: the
    /// long-form speech recognizer, which was more accurate on long sentences in testing.
    private static func recognizerKind(for card: Card?) -> SpeechAnalyzerTranscriber.Kind {
        card?.deck?.gradingStyle == .explain ? .speech : .dictation
    }

    private func transcriber(for language: String, kind: SpeechAnalyzerTranscriber.Kind) async -> (any Transcriber)? {
        let key = "\(language)|\(kind.rawValue)"
        if let existing = transcribers[key] { return existing }
        let made = await TranscriberFactory.make(locale: Locale(identifier: language), kind: kind)
        sessionLog.info("transcriber \(String(describing: type(of: made))) for \(language): preparing")
        do { try await made.prepare() } catch {
            sessionLog.error("transcriber prepare failed: \(error.localizedDescription)")
            return nil
        }
        sessionLog.info("transcriber prepared")
        transcribers[key] = made
        return made
    }

    private func startListening(_ id: UUID) {
        state = .listeningForAnswer(cardID: id)
        earcons.play(.listening)
    }

    private func grade(_ card: Card, transcript: String) {
        flow?.cancel()
        speaker.stop()
        state = .grading(cardID: card.id, transcript: transcript)
        flow = Task {
            let result: GradeResult
            if card.deck?.gradingStyle == .explain {
                result = await explainer.grade(.init(question: card.front, answer: card.back, keyPoints: card.keyPoints),
                                               spoken: transcript)
            } else {
                result = await chain.grade(spoken: transcript, expected: card.back, alternates: card.alternates)
            }
            guard !Task.isCancelled else { return }
            record(card, verdict: result.verdict, transcript: transcript)
            earcons.play(result.verdict == .correct ? .correct : result.verdict == .partial ? .partial : .wrong)
            if result.verdict == .wrong, !isLooping { queue.requeueCurrent() }

            let feedback = result.feedback ?? Self.defaultFeedback(result.verdict, answer: card.back)
            lastFeedback = feedback
            state = .speakingFeedback(cardID: card.id, verdict: result.verdict)
            await speak(feedback, card: card)
            guard !Task.isCancelled else { return }
            proceedAfterFeedback()
        }
    }

    private func proceedAfterFeedback() {
        if !isLooping { queue.advance() }
        presentCurrent()
    }

    private func finish(announce: Bool) {
        flow?.cancel()
        speaker.stop()
        state = .finished
        let correct = correctCount, reviewed = reviewedCount
        flow = Task {
            if announce {
                earcons.play(.sessionDone)
                await say("Session complete. You got \(correct) of \(reviewed) right.")
            }
            await teardown()
        }
    }

    // MARK: Input

    /// The user started talking: stop speaking at once so they can be heard.
    private func bargeIn() {
        speaker.stop()
        if case .speakingPrompt(let id) = state {
            flow?.cancel()
            state = .listeningForAnswer(cardID: id)
        } else if case .speakingFeedback = state {
            // Wait for what they say: a command, or anything else to move on.
            flow?.cancel()
        }
    }

    func handleUtterance(_ transcript: String) async {
        let text = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        lastHeard = text

        if state == .paused {
            if let command = parser.parse(text), [.resume, .pause, .stop, .next, .back, .replay].contains(command) {
                await handle(command == .pause ? .resume : command)
            }
            return
        }

        if let command = parser.parse(text) {
            // A card whose answer is literally a command word ("back", "easy") is answered, not obeyed.
            if case .listeningForAnswer(let id) = state, let card = cards[id], isLiteralAnswer(text, for: card) {
                grade(card, transcript: text)
            } else {
                await handle(command)
            }
            return
        }

        switch state {
        case .speakingPrompt(let id), .listeningForAnswer(let id):
            guard let card = cards[id] else { return }
            if text.isEmpty {
                // Nothing recognized (a cough, or a press without speaking): read the card again.
                presentCurrent()
            } else {
                grade(card, transcript: text)
            }
        case .speakingFeedback:
            proceedAfterFeedback()
        default:
            break
        }
    }

    // MARK: Commands

    func handle(_ command: VoiceCommand) async {
        let before = state
        switch command {
        case .next:
            queue.advance()
            presentCurrent()
        case .back:
            queue.goBack()
            presentCurrent()
        case .replay:
            presentCurrent()
        case .loopOn:
            isLooping = true
            gradedWhileLooping = []
            aside("Looping this card.", resume: before)
        case .loopOff:
            isLooping = false
            aside("Loop off.", resume: before)
        case .slower:
            settings.speechRate = max(0.5, settings.speechRate - 0.15)
            aside("Slower.", resume: before)
        case .faster:
            settings.speechRate = min(1.6, settings.speechRate + 0.15)
            aside("Faster.", resume: before)
        case .reveal:
            reveal()
        case .markHard, .markEasy:
            override(command == .markHard ? .hard : .easy)
            aside(command == .markHard ? "Marked hard." : "Marked easy.", resume: before)
        case .pause:
            if state == .paused {
                presentCurrent()
            } else {
                flow?.cancel()
                speaker.stop()
                state = .paused
                flow = Task { await say("Paused. Say resume when you're ready.") }
            }
        case .resume:
            if state == .paused { presentCurrent() }
        case .stop:
            finish(announce: true)
        case .remaining:
            let count = queue.remaining
            aside("\(count) \(count == 1 ? "card" : "cards") left.", resume: before)
        case .help:
            aside(HowToUse.spokenCommandList, resume: before)
        }
    }

    /// Speaks a short confirmation, then returns to what the session was doing without
    /// re-reading the card (the user can say "replay" for that).
    private func aside(_ message: String, resume previous: SessionState) {
        flow?.cancel()
        speaker.stop()
        flow = Task {
            await say(message)
            guard !Task.isCancelled else { return }
            switch previous {
            case .speakingPrompt(let id), .listeningForAnswer(let id), .grading(let id, _):
                startListening(id)
            case .speakingFeedback:
                proceedAfterFeedback()
            default:
                break
            }
        }
    }

    private func reveal() {
        guard let id = queue.current, let card = cards[id] else { return }
        flow?.cancel()
        speaker.stop()
        if case .speakingFeedback = state {
            // Already graded; just say the answer again.
        } else {
            record(card, verdict: .wrong, transcript: "")
            if !isLooping { queue.requeueCurrent() }
        }
        state = .speakingFeedback(cardID: id, verdict: .wrong)
        lastFeedback = "The answer is \(card.back)."
        flow = Task {
            await speak(lastFeedback, card: card)
            guard !Task.isCancelled else { return }
            proceedAfterFeedback()
        }
    }

    // MARK: Scheduling

    private func record(_ card: Card, verdict: Verdict, transcript: String) {
        if isLooping {
            guard !gradedWhileLooping.contains(card.id) else { return }
            gradedWhileLooping.insert(card.id)
        }
        let previous = card.srs
        let grade = RecallGrade(verdict)
        card.srs = scheduler.schedule(previous, grade: grade)
        let log = ReviewLog(cardID: card.id, transcript: transcript, verdict: verdict, grade: grade)
        modelContext.insert(log)
        lastReview = (card, previous, log)
        reviewedCount += 1
        if verdict == .correct { correctCount += 1 }
        try? modelContext.save()
    }

    /// "Mark hard" / "mark easy": reschedule the last graded card with the user's grade instead.
    private func override(_ grade: RecallGrade) {
        guard let last = lastReview else { return }
        last.card.srs = scheduler.schedule(last.previous, grade: grade)
        last.log.gradeRaw = grade.rawValue
        try? modelContext.save()
    }

    // MARK: Helpers

    private func speak(_ text: String, card: Card) async {
        await talk(text, language: card.deck?.language ?? "en-US")
    }

    private func say(_ text: String) async {
        await talk(text, language: "en-US")
    }

    /// All speech goes through here so always-listening mode knows when the app is talking.
    private func talk(_ text: String, language: String) async {
        let listener = input as? AlwaysListeningInput
        listener?.setPlaybackActive(true)
        await speaker.speak(text, language: language, rate: settings.speechRate)
        listener?.setPlaybackActive(false)
    }

    private func isLiteralAnswer(_ text: String, for card: Card) -> Bool {
        let said = normalizer.tokens(text)
        return ([card.back] + card.alternates).contains { normalizer.tokens($0) == said }
    }

    static func defaultFeedback(_ verdict: Verdict, answer: String) -> String {
        switch verdict {
        case .correct: "Correct."
        case .partial: "Close. It's \(answer)."
        case .wrong: "Not quite. It's \(answer)."
        }
    }

    private func interrupted() {
        flow?.cancel()
        speaker.stop()
        if state != .finished { state = .paused }
    }

    private func interruptionEnded(resume: Bool) {
        try? hub.restart()
        if resume, state == .paused { presentCurrent() }
    }

    private func fail(_ message: String) {
        sessionLog.error("fail: \(message)")
        errorMessage = message
        state = .finished
        Task { await teardown() }
    }

    private func teardown() async {
        guard !tornDown else { return }
        tornDown = true
        await input?.deactivate()
        hub.stop()
        audioSession.deactivate()
        pocket.disable()
        remote.deactivate()
        try? modelContext.save()
    }
}
