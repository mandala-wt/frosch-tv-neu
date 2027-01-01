import Foundation

public final class FavoritesStore: @unchecked Sendable {
    public static let shared = FavoritesStore()
    private let key = "froschtv-favorites"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> [FavoriteChannel] {
        guard let data = defaults.data(forKey: key),
              let items = try? JSONDecoder().decode([FavoriteChannel].self, from: data) else {
            return []
        }
        return Array(items.prefix(80))
    }

    public func isFavorite(_ login: String) -> Bool {
        load().contains { $0.login == login.lowercased() }
    }

    @discardableResult
    public func toggle(_ channel: FavoriteChannel) -> [FavoriteChannel] {
        var current = load()
        if current.contains(where: { $0.login == channel.login }) {
            current.removeAll { $0.login == channel.login }
            DiagnosticRingBuffer.shared.record(category: "favoriten", message: "Favorit entfernt")
        } else {
            current.insert(channel, at: 0)
            current = Array(current.prefix(80))
            DiagnosticRingBuffer.shared.record(category: "favoriten", message: "Favorit hinzugefügt")
        }
        save(current)
        return current
    }

    public func save(_ items: [FavoriteChannel]) {
        if let data = try? JSONEncoder().encode(items) {
            defaults.set(data, forKey: key)
        }
    }
}

public struct RecentChannel: Codable, Hashable, Sendable, Identifiable {
    public var id: String { login }
    public var login: String
    public var displayName: String
    public var profileImage: String

    public init(login: String, displayName: String, profileImage: String) {
        self.login = login
        self.displayName = displayName
        self.profileImage = profileImage
    }
}

public final class RecentStore: @unchecked Sendable {
    public static let shared = RecentStore()
    private let key = "froschtv-recent"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> [RecentChannel] {
        guard let data = defaults.data(forKey: key),
              let items = try? JSONDecoder().decode([RecentChannel].self, from: data) else { return [] }
        return Array(items.prefix(12))
    }

    public func remember(_ channel: RecentChannel) {
        let next = [channel] + load().filter { $0.login != channel.login }
        if let data = try? JSONEncoder().encode(Array(next.prefix(12))) {
            defaults.set(data, forKey: key)
        }
    }
}

public struct WatchProgress: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var login: String
    public var thumbnail: String
    public var position: Double
    public var duration: Double
    public var updatedAt: Date
    public var kind: String

    public init(id: String, title: String, login: String, thumbnail: String, position: Double, duration: Double, updatedAt: Date = Date(), kind: String) {
        self.id = id
        self.title = title
        self.login = login
        self.thumbnail = thumbnail
        self.position = position
        self.duration = duration
        self.updatedAt = updatedAt
        self.kind = kind
    }
}

public final class ProgressStore: @unchecked Sendable {
    public static let shared = ProgressStore()
    private let key = "froschtv-progress"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> [WatchProgress] {
        guard let data = defaults.data(forKey: key),
              let items = try? JSONDecoder().decode([WatchProgress].self, from: data) else { return [] }
        return items.sorted { $0.updatedAt > $1.updatedAt }
    }

    public func position(for id: String) -> Double {
        load().first { $0.id == id }?.position ?? 0
    }

    public func save(_ item: WatchProgress) {
        var items = load().filter { $0.id != item.id }
        if item.duration <= 0 || item.position < 15 || item.position > item.duration - 20 {
            // Zu nah am Anfang oder Ende: nicht als Weiterschauen behalten, außer es ist noch relevant.
            if item.position < 15 || (item.duration > 0 && item.position > item.duration - 20) {
                persist(items)
                return
            }
        }
        items.insert(item, at: 0)
        persist(Array(items.prefix(24)))
    }

    private func persist(_ items: [WatchProgress]) {
        if let data = try? JSONEncoder().encode(items) {
            defaults.set(data, forKey: key)
        }
    }
}

public final class SearchHistoryStore: @unchecked Sendable {
    public static let shared = SearchHistoryStore()
    private let key = "froschtv-searches"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> [String] {
        defaults.stringArray(forKey: key) ?? []
    }

    public func remember(_ query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let next = [trimmed] + load().filter { $0.caseInsensitiveCompare(trimmed) != .orderedSame }
        defaults.set(Array(next.prefix(12)), forKey: key)
    }

    public func clear() {
        defaults.removeObject(forKey: key)
    }
}

public enum ChatDock: String, Codable, Sendable, CaseIterable {
    case rechts, links, unten, frei
}

public enum ThemePref: String, Codable, Sendable {
    case dunkel, hell
}

public enum AccentPref: String, Codable, Sendable, CaseIterable {
    case gruen, blau, lila, orange
}

public enum QualityPref: String, Codable, Sendable, CaseIterable {
    case auto, p720 = "720", p480 = "480", p360 = "360"
}

public struct AppSettings: Codable, Equatable, Sendable {
    public var chatDock: ChatDock
    public var chatWidth: Double
    public var chatHeight: Double
    public var chatX: Double?
    public var chatY: Double?
    public var emoteSize: Double
    public var chatFontSize: Double
    public var chatDelay: Double
    public var overlayOpacity: Double
    public var chatHidden: Bool
    public var chatCompact: Bool
    public var quality: QualityPref
    public var theme: ThemePref
    public var accent: AccentPref
    public var hidePi: Bool

    public static let `default` = AppSettings(
        chatDock: .unten,
        chatWidth: 340,
        chatHeight: 280,
        chatX: nil,
        chatY: nil,
        emoteSize: 28,
        chatFontSize: 14,
        chatDelay: 0,
        overlayOpacity: 0.72,
        chatHidden: false,
        chatCompact: false,
        quality: .auto,
        theme: .dunkel,
        accent: .gruen,
        hidePi: false
    )
}

public final class SettingsStore: @unchecked Sendable {
    public static let shared = SettingsStore()
    private let key = "froschtv-settings"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> AppSettings {
        guard let data = defaults.data(forKey: key),
              let settings = try? JSONDecoder().decode(AppSettings.self, from: data) else {
            return .default
        }
        return settings
    }

    public func save(_ settings: AppSettings) {
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: key)
        }
    }
}
