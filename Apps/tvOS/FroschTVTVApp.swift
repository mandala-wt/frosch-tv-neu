import SwiftUI
import FroschKit

/// Platzhalter. Die eigentliche Apple-TV-Oberfläche baut Claude Code.
/// Dieses Target hängt bereits an FroschKit, damit der gemeinsame Kern wiederverwendet werden kann.
@main
struct FroschTVTVApp: App {
    var body: some Scene {
        WindowGroup {
            VStack(spacing: 16) {
                Text("FroschTV")
                    .font(.largeTitle)
                Text("Die Apple-TV-Oberfläche folgt.")
                    .foregroundStyle(.secondary)
            }
        }
    }
}
