import SwiftUI

/// Input mode, speech rate and pocket mode.
struct SettingsView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var appState = appState
        Form {
            Picker("Listening", selection: $appState.inputMode) {
                Text("Hold to talk").tag(AppState.InputMode.pushToTalk)
                Text("Always listening").tag(AppState.InputMode.alwaysListening)
            }
            Slider(value: $appState.speechRate, in: 0.5...1.5) { Text("Speech rate") }
            Toggle("Pocket mode", isOn: $appState.pocketModeEnabled)
        }
        .navigationTitle("Settings")
    }
}
