@preconcurrency import AVFoundation
@preconcurrency import Speech

/// `Transcriber` backed by iOS 26 `SpeechAnalyzer` (fully on-device).
///
/// Two analyzer modules are supported:
/// - `.dictation`: `DictationTranscriber` with the `.shortForm` hint, tuned for the one or two word
///   utterances flashcard answers and commands are made of. The default.
/// - `.speech`: `SpeechTranscriber`, the general long-form model.
///
/// Each pass sets `AnalysisContext.contextualStrings` to the deck's answers and the command phrases,
/// which biases recognition toward words the user is likely to say ("loop" rather than "blue").
///
/// The language model is an on-device asset managed by `AssetInventory`; `prepare()` installs it
/// if needed (this one-time download is the only network use, and is skipped when the asset is
/// already on the device). A new analyzer is created for each pass, which keeps passes independent.
final class SpeechAnalyzerTranscriber: Transcriber, @unchecked Sendable {
    enum Kind: String, Sendable { case dictation, speech }

    let kind: Kind
    private let locale: Locale
    private let lock = NSLock()
    private var pass = PassState()

    private struct PassState {
        var input: AsyncStream<AnalyzerInput>.Continuation?
        var converter: BufferConverter?
    }

    private var analyzer: SpeechAnalyzer?
    private var resultsTask: Task<Void, Never>?

    init(locale: Locale, kind: Kind = .dictation) {
        self.locale = locale
        self.kind = kind
    }

    func prepare() async throws {
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [makeModule().module]) {
            try await request.downloadAndInstall()
        }
    }

    func start(contextualStrings: [String]) async throws -> AsyncStream<TranscriptUpdate> {
        await finish()
        let (module, results) = makeModule()
        let analyzer = SpeechAnalyzer(modules: [module])
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [module]) else {
            throw TranscriberError.unavailable
        }
        if !contextualStrings.isEmpty {
            let context = AnalysisContext()
            context.contextualStrings[.general] = Array(Set(contextualStrings)).sorted()
            try? await analyzer.setContext(context)
        }
        try await analyzer.prepareToAnalyze(in: format)

        let (inputStream, inputContinuation) = AsyncStream<AnalyzerInput>.makeStream()
        lock.withLock {
            pass.input = inputContinuation
            pass.converter = BufferConverter(outputFormat: format)
        }
        try await analyzer.start(inputSequence: inputStream)
        self.analyzer = analyzer

        let (updates, updatesContinuation) = AsyncStream<TranscriptUpdate>.makeStream()
        resultsTask = Task {
            var finalized = ""
            var volatile = ""
            do {
                for try await (text, isFinal) in results {
                    if isFinal {
                        finalized = Self.join(finalized, text)
                        volatile = ""
                    } else {
                        volatile = text
                    }
                    updatesContinuation.yield(TranscriptUpdate(text: Self.join(finalized, volatile), isFinal: false))
                }
            } catch {
                // A failed pass ends with whatever was heard.
            }
            // Text the engine never finalized is still the best guess of what was said.
            updatesContinuation.yield(TranscriptUpdate(text: Self.join(finalized, volatile), isFinal: true))
            updatesContinuation.finish()
        }
        return updates
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        lock.withLock {
            guard let input = pass.input, let converted = pass.converter?.convert(buffer) else { return }
            input.yield(AnalyzerInput(buffer: converted))
        }
    }

    func finish() async {
        let input = lock.withLock { () -> AsyncStream<AnalyzerInput>.Continuation? in
            defer { pass.input = nil; pass.converter = nil }
            return pass.input
        }
        input?.finish()
        if let analyzer {
            try? await analyzer.finalizeAndFinishThroughEndOfInput()
        }
        await resultsTask?.value
        analyzer = nil
        resultsTask = nil
    }

    /// The analyzer module plus its results flattened to (text, isFinal).
    private func makeModule() -> (module: any SpeechModule, results: AsyncThrowingStream<(String, Bool), Error>) {
        switch kind {
        case .dictation:
            let module = DictationTranscriber(locale: locale,
                                              contentHints: [.shortForm],
                                              transcriptionOptions: [],
                                              reportingOptions: [.volatileResults],
                                              attributeOptions: [])
            return (module, Self.flatten(module.results) { (String($0.text.characters), $0.isFinal) })
        case .speech:
            let module = SpeechTranscriber(locale: locale,
                                           transcriptionOptions: [],
                                           reportingOptions: [.volatileResults],
                                           attributeOptions: [])
            return (module, Self.flatten(module.results) { (String($0.text.characters), $0.isFinal) })
        }
    }

    private static func flatten<S: AsyncSequence & Sendable>(
        _ sequence: S, _ transform: @escaping @Sendable (S.Element) -> (String, Bool)
    ) -> AsyncThrowingStream<(String, Bool), Error> where S.Element: Sendable {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await element in sequence { continuation.yield(transform(element)) }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private static func join(_ a: String, _ b: String) -> String {
        let left = a.trimmingCharacters(in: .whitespaces)
        let right = b.trimmingCharacters(in: .whitespaces)
        if left.isEmpty { return right }
        if right.isEmpty { return left }
        return left + " " + right
    }
}
