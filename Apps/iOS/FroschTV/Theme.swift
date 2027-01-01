import SwiftUI
import FroschKit

enum FroschTheme {
    static func background(_ theme: ThemePref) -> Color {
        theme == .hell ? Color(red: 0.949, green: 0.949, blue: 0.969) : .black
    }

    static func surface(_ theme: ThemePref) -> Color {
        theme == .hell ? .white : Color(red: 0.110, green: 0.110, blue: 0.118)
    }

    static func text(_ theme: ThemePref) -> Color {
        theme == .hell ? Color(red: 0.110, green: 0.110, blue: 0.118) : Color(red: 0.961, green: 0.961, blue: 0.969)
    }

    static func muted(_ theme: ThemePref) -> Color {
        theme == .hell ? Color(red: 0.424, green: 0.424, blue: 0.439) : Color(red: 0.557, green: 0.557, blue: 0.576)
    }

    static func accent(_ pref: AccentPref, theme: ThemePref) -> Color {
        switch (pref, theme) {
        case (.gruen, .dunkel): return Color(red: 0.188, green: 0.820, blue: 0.345)
        case (.blau, .dunkel): return Color(red: 0.039, green: 0.518, blue: 1)
        case (.lila, .dunkel): return Color(red: 0.749, green: 0.353, blue: 0.949)
        case (.orange, .dunkel): return Color(red: 1, green: 0.624, blue: 0.039)
        case (.gruen, .hell): return Color(red: 0.141, green: 0.541, blue: 0.239)
        case (.blau, .hell): return Color(red: 0, green: 0.478, blue: 1)
        case (.lila, .hell): return Color(red: 0.537, green: 0.267, blue: 0.671)
        case (.orange, .hell): return Color(red: 0.788, green: 0.204, blue: 0)
        }
    }

    static let live = Color(red: 1, green: 0.271, blue: 0.227)
    static let star = Color(red: 1, green: 0.839, blue: 0.039)
}
