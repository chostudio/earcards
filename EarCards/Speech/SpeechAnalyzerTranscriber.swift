import AVFoundation
import Speech

/// `Transcriber` backed by iOS 26 `SpeechAnalyzer` + `SpeechTranscriber` (fully on-device).
///
/// Needs the language asset installed through `AssetInventory`; `isAvailable` is false on some
/// older iPhones, in which case the app falls back to `LegacySFTranscriber`.
final class SpeechAnalyzerTranscriber: Transcriber {
    func start(contextualStrings: [String]) async throws -> AsyncStream<TranscriptUpdate> {
        // TODO: create SpeechTranscriber(locale:preset:), SpeechAnalyzer(modules:), feed an
        //   AsyncStream<AnalyzerInput>, map transcriber.results into TranscriptUpdate.
        AsyncStream { $0.finish() }
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        // TODO: convert to the analyzer's best format and yield an AnalyzerInput.
    }

    func finish() async {
        // TODO: finish the input stream and finalize the analyzer.
    }
}
