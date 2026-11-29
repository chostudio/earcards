@preconcurrency import AVFoundation
@preconcurrency import Speech

/// `Transcriber` backed by iOS 26 `SpeechAnalyzer` + `SpeechTranscriber` (fully on-device).
///
/// The language model is an on-device asset managed by `AssetInventory`; `prepare()` installs
/// it if needed (this one-time download is the only network use, and is skipped when the asset
/// is already on the device). A new analyzer is created for each pass, which keeps passes
/// independent and makes `finish()` a clean end of input.
final class SpeechAnalyzerTranscriber: Transcriber, @unchecked Sendable {
    private let locale: Locale
    private let lock = NSLock()
    private var pass = PassState()

    private struct PassState {
        var input: AsyncStream<AnalyzerInput>.Continuation?
        var converter: BufferConverter?
    }

    private var analyzer: SpeechAnalyzer?
    private var resultsTask: Task<Void, Never>?

    init(locale: Locale) {
        self.locale = locale
    }

    func prepare() async throws {
        let transcriber = makeModule()
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await request.downloadAndInstall()
        }
    }

    func start(contextualStrings: [String]) async throws -> AsyncStream<TranscriptUpdate> {
        await finish()
        let module = makeModule()
        let analyzer = SpeechAnalyzer(modules: [module])
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [module]) else {
            throw TranscriberError.unavailable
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
            do {
                for try await result in module.results {
                    let text = String(result.text.characters)
                    if result.isFinal {
                        finalized = Self.join(finalized, text)
                        updatesContinuation.yield(TranscriptUpdate(text: finalized, isFinal: false))
                    } else {
                        updatesContinuation.yield(TranscriptUpdate(text: Self.join(finalized, text), isFinal: false))
                    }
                }
            } catch {
                // A failed pass ends with whatever was finalized.
            }
            updatesContinuation.yield(TranscriptUpdate(text: finalized, isFinal: true))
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

    private func makeModule() -> SpeechTranscriber {
        SpeechTranscriber(locale: locale,
                          transcriptionOptions: [],
                          reportingOptions: [.volatileResults],
                          attributeOptions: [])
    }

    private static func join(_ a: String, _ b: String) -> String {
        let left = a.trimmingCharacters(in: .whitespaces)
        let right = b.trimmingCharacters(in: .whitespaces)
        if left.isEmpty { return right }
        if right.isEmpty { return left }
        return left + " " + right
    }
}
