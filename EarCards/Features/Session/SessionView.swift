import SwiftUI
import SwiftData

/// The in-session screen. Visuals are large, high contrast and optional: the session is meant to
/// run without looking. In hold-to-talk mode the whole screen is the talk button; with VoiceOver,
/// direct touch lets the hold reach the app, and the magic tap (two-finger double tap) pauses.
struct SessionView: View {
    let cards: [Card]

    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var coordinator: SessionCoordinator?
    @State private var isHolding = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let coordinator {
                content(coordinator)
            } else {
                ProgressView().tint(.white)
            }
        }
        .task {
            guard coordinator == nil else { return }
            let session = SessionCoordinator(settings: appState, modelContext: modelContext)
            coordinator = session
            await session.start(cards: cards)
        }
        .statusBarHidden()
    }

    @ViewBuilder
    private func content(_ coordinator: SessionCoordinator) -> some View {
        VStack(spacing: 28) {
            HStack {
                Text("\(coordinator.remaining) left")
                Spacer()
                if coordinator.isLooping { Label("Loop", systemImage: "repeat") }
            }
            .font(.title2.bold())
            .foregroundStyle(.white.opacity(0.7))

            Spacer()

            Text(status(coordinator))
                .font(.system(size: 52, weight: .heavy, design: .rounded))
                .foregroundStyle(color(coordinator))

            Text(coordinator.errorMessage ?? (coordinator.currentPrompt.isEmpty ? coordinator.startupDetail : coordinator.currentPrompt))
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)

            if !coordinator.lastHeard.isEmpty {
                Text("“\(coordinator.lastHeard)”")
                    .font(.title2)
                    .foregroundStyle(.white.opacity(0.7))
            }
            if !coordinator.lastFeedback.isEmpty {
                Text(coordinator.lastFeedback)
                    .font(.title2.bold())
                    .foregroundStyle(.white)
            }

            Spacer()

            if coordinator.pushToTalk != nil {
                Text(isHolding ? "Listening… let go when done" : "Hold anywhere to answer")
                    .font(.title3)
                    .foregroundStyle(.white.opacity(0.8))
            } else {
                Text("Just talk. Say “pause” or “stop” any time.")
                    .font(.title3)
                    .foregroundStyle(.white.opacity(0.8))
            }

            Button {
                coordinator.stop()
                dismiss()
            } label: {
                Text("End Session")
                    .font(.title2.bold())
                    .frame(maxWidth: .infinity, minHeight: 60)
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
        }
        .padding(24)
        .contentShape(Rectangle())
        .gesture(holdGesture(coordinator))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(coordinator.pushToTalk != nil ? .allowsDirectInteraction : [])
        .accessibilityDirectTouch(coordinator.pushToTalk != nil, options: .silentOnTouch)
        .accessibilityAction(.magicTap) {
            Task { await coordinator.handle(.pause) }
        }
        .accessibilityAction(named: "End session") {
            coordinator.stop()
            dismiss()
        }
    }

    private func holdGesture(_ coordinator: SessionCoordinator) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { _ in
                guard let ptt = coordinator.pushToTalk, !isHolding else { return }
                isHolding = true
                ptt.pressBegan()
            }
            .onEnded { _ in
                guard let ptt = coordinator.pushToTalk, isHolding else { return }
                isHolding = false
                ptt.pressEnded()
            }
    }

    private func status(_ coordinator: SessionCoordinator) -> String {
        switch coordinator.state {
        case .idle: "Starting"
        case .speakingPrompt: "Listen"
        case .listeningForAnswer: "Your answer"
        case .grading: "Checking"
        case .speakingFeedback(_, let verdict): verdict.rawValue.capitalized
        case .paused: "Paused"
        case .finished: coordinator.errorMessage == nil ? "Done" : "Can't start"
        }
    }

    private func color(_ coordinator: SessionCoordinator) -> Color {
        switch coordinator.state {
        case .speakingFeedback(_, .correct): .green
        case .speakingFeedback(_, .partial): .yellow
        case .speakingFeedback(_, .wrong): .orange
        case .listeningForAnswer: .cyan
        default: .white
        }
    }
}
