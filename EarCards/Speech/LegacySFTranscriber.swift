@preconcurrency import AVFoundation
@preconcurrency import Speech

/// `Transcriber` backed by `SFSpeechRecognizer`, on-device when the device supports it.
///
/// Used where SpeechTranscriber is unavailable, and when a deck has unusual vocabulary, since
/// `contextualStrings` biases recognition toward the deck's answers.
final class LegacySFTranscriber: Transcriber, @unchecked Sendable {
    private let recognizer: SFSpeechRecognizer?
    private let lock = NSLock()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var done: AsyncStream<TranscriptUpdate>.Continuation?

    init(locale: Locale) {
        recognizer = SFSpeechRecognizer(locale: locale)
    }

    func prepare() async throws {
        let status = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard status == .authorized else { throw TranscriberError.notAuthorized }
        guard recognizer?.isAvailable == true else { throw TranscriberError.unavailable }
    }

    func start(contextualStrings: [String]) async throws -> AsyncStream<TranscriptUpdate> {
        await finish()
        guard let recognizer, recognizer.isAvailable else { throw TranscriberError.unavailable }

        let newRequest = SFSpeechAudioBufferRecognitionRequest()
        newRequest.shouldReportPartialResults = true
        newRequest.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        newRequest.contextualStrings = Array(contextualStrings.prefix(100))
        newRequest.taskHint = .confirmation
        lock.withLock { request = newRequest }

        let (updates, continuation) = AsyncStream<TranscriptUpdate>.makeStream()
        done = continuation
        let latest = LatestText()
        task = recognizer.recognitionTask(with: newRequest) { result, error in
            if let result {
                let text = result.bestTranscription.formattedString
                latest.set(text)
                continuation.yield(TranscriptUpdate(text: text, isFinal: result.isFinal))
                if result.isFinal { continuation.finish() }
            } else if error != nil {
                // No speech or a failed pass: report what we had as final.
                continuation.yield(TranscriptUpdate(text: latest.get(), isFinal: true))
                continuation.finish()
            }
        }
        return updates
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        lock.withLock { request?.append(buffer) }
    }

    func finish() async {
        let current = lock.withLock { () -> SFSpeechAudioBufferRecognitionRequest? in
            defer { request = nil }
            return request
        }
        current?.endAudio()
        task = nil
        done = nil
    }
}

/// The newest partial transcript, shared with the recognizer's callback thread.
private final class LatestText: @unchecked Sendable {
    private let lock = NSLock()
    private var text = ""
    func set(_ value: String) { lock.withLock { text = value } }
    func get() -> String { lock.withLock { text } }
}
