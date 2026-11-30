import SwiftUI

/// Input mode, speech rate and pocket mode.
struct SettingsView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var appState = appState
        Form {
            Section {
                Picker("Listening", selection: $appState.inputMode) {
                    Text("Always listening").tag(AppState.InputMode.alwaysListening)
                    Text("Hold to talk").tag(AppState.InputMode.pushToTalk)
                }
                .pickerStyle(.inline)
            } footer: {
                Text("Always listening lets you talk any time, even over the app. Hold to talk is more reliable in noisy places.")
            }
            Section("Speech rate") {
                Slider(value: $appState.speechRate, in: 0.5...1.6, step: 0.05) { Text("Speech rate") }
            }
            Section {
                Toggle("Pocket mode", isOn: $appState.pocketModeEnabled)
            } footer: {
                Text("Keeps the screen from locking and turns it off when the phone is in your pocket, so the review keeps going.")
            }
        }
        .navigationTitle("Settings")
    }
}
