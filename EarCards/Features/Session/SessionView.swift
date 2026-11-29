import SwiftUI

/// The in-session screen. The whole screen is one hold-to-talk surface; visuals are large,
/// high contrast and optional, since the session is meant to run without looking.
struct SessionView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var coordinator = SessionCoordinator()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 32) {
                Text(statusText)
                    .font(.system(size: 44, weight: .bold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                Button("End") {
                    coordinator.stop()
                    dismiss()
                }
                .font(.title)
            }
        }
        .accessibilityElement(children: .combine)
        // TODO: long-press gesture driving PushToTalkInput.pressBegan / pressEnded.
        .task { await coordinator.start() }
    }

    private var statusText: String {
        switch coordinator.state {
        case .idle: "Ready"
        case .speakingPrompt: "Listen"
        case .listeningForAnswer: "Your answer"
        case .grading: "Checking"
        case .speakingFeedback(_, let verdict): verdict.rawValue.capitalized
        case .paused: "Paused"
        case .finished: "Done"
        }
    }
}
