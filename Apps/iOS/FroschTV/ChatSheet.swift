import SwiftUI
import FroschKit

struct ChatSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Toggle("Chat ausblenden", isOn: binding(\.chatHidden))
                Toggle("Kompakt", isOn: binding(\.chatCompact))
                Picker("Chat", selection: binding(\.chatDock)) {
                    Text("Unten").tag(ChatDock.unten)
                    Text("Rechts").tag(ChatDock.rechts)
                    Text("Links").tag(ChatDock.links)
                    Text("Frei").tag(ChatDock.frei)
                }
                Slider(value: binding(\.overlayOpacity), in: 0.25...1) {
                    Text("Deckkraft")
                }
                Slider(value: binding(\.chatFontSize), in: 12...22) {
                    Text("Schrift")
                }
                Slider(value: binding(\.emoteSize), in: 18...48) {
                    Text("Emotes")
                }
                Slider(value: binding(\.chatDelay), in: 0...15) {
                    Text("Verzögerung")
                }
            }
            .navigationTitle("Chat")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
        }
        .onDisappear {
            DiagnosticRingBuffer.shared.record(category: "chat", message: "Chat-Einstellungen geändert")
        }
    }

    private func binding<T>(_ keyPath: WritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(
            get: { model.settings[keyPath: keyPath] },
            set: { value in
                var next = model.settings
                next[keyPath: keyPath] = value
                model.saveSettings(next)
            }
        )
    }
}
