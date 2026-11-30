import SwiftUI
import AVFoundation
import UIKit

/// First-launch explanation of how a hands-free review works and what you can say.
/// Read aloud automatically (unless VoiceOver is already reading the screen).
struct WelcomeView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var reader = WelcomeReader()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    Text("Study flashcards by ear. You never have to look at the screen.")
                        .font(.title3)
                        .foregroundStyle(.secondary)

                    VStack(alignment: .leading, spacing: 20) {
                        ForEach(Array(HowToUse.steps.enumerated()), id: \.offset) { index, step in
                            HStack(alignment: .top, spacing: 14) {
                                Text("\(index + 1)")
                                    .font(.title2.bold())
                                    .frame(width: 40, height: 40)
                                    .background(Circle().fill(.tint.opacity(0.18)))
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(step.title).font(.title3.bold())
                                    Text(step.detail).foregroundStyle(.secondary)
                                }
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Things you can say").font(.title2.bold())
                        ForEach(HowToUse.commands) { command in
                            HStack(alignment: .firstTextBaseline) {
                                Text("\u{201C}\(command.phrase)\u{201D}")
                                    .font(.body.bold())
                                    .frame(minWidth: 130, alignment: .leading)
                                Text(command.meaning).foregroundStyle(.secondary)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }

                    Text("Noisy place? In Settings, switch to Hold to talk: hold anywhere on the screen while you speak.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .padding()
            }
            .navigationTitle("Welcome to EarCards")
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 10) {
                    Button {
                        reader.toggle()
                    } label: {
                        Label(reader.isSpeaking ? "Stop reading" : "Read it to me",
                              systemImage: reader.isSpeaking ? "stop.fill" : "speaker.wave.2.fill")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("readWelcome")

                    Button {
                        dismiss()
                    } label: {
                        Text("Get started")
                            .font(.title3.bold())
                            .frame(maxWidth: .infinity, minHeight: 52)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("getStarted")
                }
                .padding()
                .background(.bar)
            }
        }
        .onAppear {
            if !UIAccessibility.isVoiceOverRunning { reader.start() }
        }
        .onDisappear { reader.stop() }
    }
}

/// Plain AVSpeechSynthesizer playback for the welcome text (no session engine is running yet).
@MainActor
@Observable
final class WelcomeReader: NSObject, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    var isSpeaking = false

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func toggle() { isSpeaking ? stop() : start() }

    func start() {
        synthesizer.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: HowToUse.spokenWelcome)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        synthesizer.speak(utterance)
        isSpeaking = true
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        isSpeaking = false
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.isSpeaking = false }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in self.isSpeaking = false }
    }
}

#Preview { WelcomeView() }
