import Foundation
import os

/// Asks a question out loud and returns what the user says next: the building block of creating
/// decks and cards by voice. Uses the same audio stack as a review (shared engine with echo
/// cancellation, so the user can answer before the prompt finishes).
@MainActor
@Observable
final class VoiceComposer {
    private(set) var isListening = false
    private(set) var isRunning = false
    /// Live words of the current utterance are not streamed; this is the last finished one.
    private(set) var lastHeard = ""

    @ObservationIgnored private let audioSession = AudioSessionManager()
    @ObservationIgnored private let hub = AudioEngineHub()
    @ObservationIgnored private lazy var speaker = Speaker(hub: hub)
    @ObservationIgnored private lazy var earcons = EarconPlayer(hub: hub)
    @ObservationIgnored private var input: AlwaysListeningInput?
    @ObservationIgnored private var waiter: CheckedContinuation<String?, Never>?
    @ObservationIgnored private var timeout: Task<Void, Never>?
    var speechRate = 1.0

    enum StartError: LocalizedError {
        case microphone, recognizer, audio(String)
        var errorDescription: String? {
            switch self {
            case .microphone: "EarCards needs the microphone. Turn it on in Settings."
            case .recognizer: "Speech recognition is not available. Check Settings, Privacy, Speech Recognition."
            case .audio(let detail): "Could not start audio: \(detail)"
            }
        }
    }

    func start() async throws {
        guard !isRunning else { return }
        guard await audioSession.requestMicrophonePermission() else { throw StartError.microphone }
        do {
            try audioSession.configure()
            try hub.start(voiceProcessing: true)
        } catch {
            throw StartError.audio(error.localizedDescription)
        }
        let transcriber = await TranscriberFactory.make(locale: Locale(identifier: "en-US"))
        do { try await transcriber.prepare() } catch { throw StartError.recognizer }
        let input = AlwaysListeningInput(hub: hub, transcriber: transcriber)
        // Dictating a question takes thought: wait for a 1.5 second pause.
        input.setPause(ms: 1_500, maxUtteranceMs: 45_000)
        input.onSpeechStart = { [weak self] in self?.speaker.stop() }
        input.onUtterance = { [weak self] utterance in self?.deliver(utterance.transcript) }
        try await input.activate()
        self.input = input
        isRunning = true
    }

    /// Speaks `prompt`, then waits for one utterance. Returns nil after `timeoutSeconds` of silence
    /// or when stopped. `hints` bias recognition (deck names, command words).
    func ask(_ prompt: String, hints: [String] = [], timeoutSeconds: Double = 25) async -> String? {
        guard let input else { return nil }
        input.contextualStrings = hints
        finishWaiting(with: nil)
        return await withCheckedContinuation { continuation in
            waiter = continuation
            Task {
                await say(prompt)
                guard waiter != nil else { return }
                earcons.play(.listening)
                isListening = true
                timeout = Task {
                    try? await Task.sleep(for: .seconds(timeoutSeconds))
                    guard !Task.isCancelled, input.isCapturing == false else { return }
                    finishWaiting(with: nil)
                }
            }
        }
    }

    /// Speaks without waiting for a reply.
    func say(_ text: String) async {
        input?.setPlaybackActive(true)
        await speaker.speak(text, language: "en-US", rate: speechRate)
        input?.setPlaybackActive(false)
    }

    func play(_ earcon: Earcon) { earcons.play(earcon) }

    func stop() async {
        finishWaiting(with: nil)
        speaker.stop()
        guard isRunning else { return }
        isRunning = false
        await input?.deactivate()
        input = nil
        hub.stop()
        audioSession.deactivate()
    }

    private func deliver(_ transcript: String) {
        let text = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        lastHeard = text
        sessionLog.info("composer heard: \(text, privacy: .public)")
        guard !text.isEmpty else { return }
        finishWaiting(with: text)
    }

    private func finishWaiting(with text: String?) {
        timeout?.cancel()
        timeout = nil
        isListening = false
        waiter?.resume(returning: text)
        waiter = nil
    }
}
