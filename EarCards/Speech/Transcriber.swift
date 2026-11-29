import AVFoundation

/// One update from a speech-to-text engine.
struct TranscriptUpdate: Sendable, Equatable {
    var text: String
    /// True once the engine will not revise this text any more.
    var isFinal: Bool
}

/// On-device speech to text, fed mic buffers from `AudioEngineHub`.
///
/// Implementations: `SpeechAnalyzerTranscriber` (iOS 26 SpeechAnalyzer, preferred) and
/// `LegacySFTranscriber` (SFSpeechRecognizer, for devices where SpeechTranscriber is unavailable
/// and for decks that need contextual-strings biasing).
protocol Transcriber: AnyObject {
    /// Starts a recognition pass and returns its stream of updates.
    func start(contextualStrings: [String]) async throws -> AsyncStream<TranscriptUpdate>
    /// Feeds one mic buffer into the current pass.
    func append(_ buffer: AVAudioPCMBuffer)
    /// Ends the current pass; the stream finishes after the final update.
    func finish() async
}
