@preconcurrency import AVFoundation
@preconcurrency import Speech

/// One update from a speech-to-text engine.
struct TranscriptUpdate: Sendable, Equatable {
    /// The full text of the current pass so far (finalized text plus any volatile tail).
    var text: String
    /// True once the engine will not revise this text any more.
    var isFinal: Bool
}

/// On-device speech to text, fed mic buffers from `AudioEngineHub`.
///
/// Implementations: `SpeechAnalyzerTranscriber` (iOS 26 SpeechAnalyzer, preferred) and
/// `LegacySFTranscriber` (SFSpeechRecognizer, for devices where SpeechTranscriber is unavailable
/// and for decks that need contextual-strings biasing).
///
/// `append` is called from the audio thread, so implementations must be thread safe.
protocol Transcriber: AnyObject, Sendable {
    /// Loads models and permissions ahead of time so the first pass starts quickly.
    func prepare() async throws
    /// Starts a recognition pass and returns its stream of updates.
    func start(contextualStrings: [String]) async throws -> AsyncStream<TranscriptUpdate>
    /// Feeds one mic buffer into the current pass.
    func append(_ buffer: AVAudioPCMBuffer)
    /// Ends the current pass; the stream finishes after the final update.
    func finish() async
}

enum TranscriberError: Error {
    case notAuthorized
    case unavailable
}

/// Chooses the best transcriber for this device and locale.
enum TranscriberFactory {
    static func make(locale: Locale, kind: SpeechAnalyzerTranscriber.Kind = .dictation) async -> any Transcriber {
        switch kind {
        case .dictation:
            if let supported = await DictationTranscriber.supportedLocale(equivalentTo: locale) {
                return SpeechAnalyzerTranscriber(locale: supported, kind: .dictation)
            }
        case .speech:
            if SpeechTranscriber.isAvailable,
               let supported = await SpeechTranscriber.supportedLocale(equivalentTo: locale) {
                return SpeechAnalyzerTranscriber(locale: supported, kind: .speech)
            }
        }
        return LegacySFTranscriber(locale: locale)
    }
}
