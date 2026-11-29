import AVFoundation
import Speech

/// `Transcriber` backed by `SFSpeechRecognizer` with `requiresOnDeviceRecognition = true`.
///
/// Used where SpeechTranscriber is unavailable, and when a deck has unusual vocabulary, since
/// `contextualStrings` biases recognition toward the deck's answers.
final class LegacySFTranscriber: Transcriber {
    func start(contextualStrings: [String]) async throws -> AsyncStream<TranscriptUpdate> {
        // TODO: SFSpeechAudioBufferRecognitionRequest with shouldReportPartialResults,
        //   requiresOnDeviceRecognition and contextualStrings; bridge the task callback to the stream.
        AsyncStream { $0.finish() }
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        // TODO: request.append(buffer).
    }

    func finish() async {
        // TODO: request.endAudio().
    }
}
