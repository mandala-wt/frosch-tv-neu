import Foundation

public struct StreamCard: Identifiable, Hashable, Codable, Sendable {
    public var id: String
    public var login: String
    public var displayName: String
    public var title: String
    public var viewers: Int
    public var game: String
    public var thumbnail: String
    public var profileImage: String
    public var startedAt: String

    public init(
        id: String,
        login: String,
        displayName: String,
        title: String,
        viewers: Int,
        game: String,
        thumbnail: String,
        profileImage: String,
        startedAt: String
    ) {
        self.id = id
        self.login = login
        self.displayName = displayName
        self.title = title
        self.viewers = viewers
        self.game = game
        self.thumbnail = thumbnail
        self.profileImage = profileImage
        self.startedAt = startedAt
    }
}

public struct VideoCard: Identifiable, Hashable, Codable, Sendable {
    public var id: String
    public var title: String
    public var lengthSeconds: Int
    public var publishedAt: String
    public var views: Int
    public var thumbnail: String
    public var type: String

    public init(
        id: String,
        title: String,
        lengthSeconds: Int,
        publishedAt: String,
        views: Int,
        thumbnail: String,
        type: String
    ) {
        self.id = id
        self.title = title
        self.lengthSeconds = lengthSeconds
        self.publishedAt = publishedAt
        self.views = views
        self.thumbnail = thumbnail
        self.type = type
    }
}

public struct ChannelHit: Identifiable, Hashable, Codable, Sendable {
    public var id: String
    public var login: String
    public var displayName: String
    public var profileImage: String
    public var live: Bool
    public var viewers: Int
    public var title: String
    public var game: String
    public var thumbnail: String
    public var startedAt: String

    public init(
        id: String,
        login: String,
        displayName: String,
        profileImage: String,
        live: Bool,
        viewers: Int,
        title: String,
        game: String,
        thumbnail: String,
        startedAt: String = ""
    ) {
        self.id = id
        self.login = login
        self.displayName = displayName
        self.profileImage = profileImage
        self.live = live
        self.viewers = viewers
        self.title = title
        self.game = game
        self.thumbnail = thumbnail
        self.startedAt = startedAt
    }
}

public struct ChannelPage: Hashable, Sendable {
    public var id: String
    public var login: String
    public var displayName: String
    public var description: String
    public var profileImage: String
    public var followers: Int
    public var live: StreamCard?
    public var archives: [VideoCard]
    public var highlights: [VideoCard]

    public init(
        id: String,
        login: String,
        displayName: String,
        description: String,
        profileImage: String,
        followers: Int,
        live: StreamCard?,
        archives: [VideoCard],
        highlights: [VideoCard]
    ) {
        self.id = id
        self.login = login
        self.displayName = displayName
        self.description = description
        self.profileImage = profileImage
        self.followers = followers
        self.live = live
        self.archives = archives
        self.highlights = highlights
    }
}

public struct VideoPage: Hashable, Sendable {
    public var id: String
    public var title: String
    public var lengthSeconds: Int
    public var publishedAt: String
    public var views: Int
    public var thumbnail: String
    public var owner: ChannelHit

    public init(
        id: String,
        title: String,
        lengthSeconds: Int,
        publishedAt: String,
        views: Int,
        thumbnail: String,
        owner: ChannelHit
    ) {
        self.id = id
        self.title = title
        self.lengthSeconds = lengthSeconds
        self.publishedAt = publishedAt
        self.views = views
        self.thumbnail = thumbnail
        self.owner = owner
    }
}

public struct HomeCatalog: Sendable {
    public var german: [StreamCard]
    public var english: [StreamCard]
    public var top: [StreamCard]

    public init(german: [StreamCard], english: [StreamCard], top: [StreamCard]) {
        self.german = german
        self.english = english
        self.top = top
    }
}

public enum ChatFragment: Hashable, Codable, Sendable {
    case text(String)
    case twitchEmote(code: String, id: String)
    case thirdParty(code: String, url: String, zeroWidth: Bool)

    private enum CodingKeys: String, CodingKey {
        case kind, text, id, url, zeroWidth
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try container.decodeIfPresent(String.self, forKey: .kind) ?? "text"
        let text = try container.decodeIfPresent(String.self, forKey: .text) ?? ""
        switch kind {
        case "twitch":
            self = .twitchEmote(code: text, id: try container.decodeIfPresent(String.self, forKey: .id) ?? "")
        case "third", "7tv", "bttv", "ffz":
            self = .thirdParty(
                code: text,
                url: try container.decodeIfPresent(String.self, forKey: .url) ?? "",
                zeroWidth: try container.decodeIfPresent(Bool.self, forKey: .zeroWidth) ?? false
            )
        default:
            self = .text(text)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .text(let text):
            try container.encode("text", forKey: .kind)
            try container.encode(text, forKey: .text)
        case .twitchEmote(let code, let id):
            try container.encode("twitch", forKey: .kind)
            try container.encode(code, forKey: .text)
            try container.encode(id, forKey: .id)
        case .thirdParty(let code, let url, let zeroWidth):
            try container.encode("third", forKey: .kind)
            try container.encode(code, forKey: .text)
            try container.encode(url, forKey: .url)
            try container.encode(zeroWidth, forKey: .zeroWidth)
        }
    }
}

public struct ChatBadge: Hashable, Codable, Sendable {
    public var set: String
    public var version: String

    public init(set: String, version: String) {
        self.set = set
        self.version = version
    }
}

public struct ChatMessage: Identifiable, Hashable, Codable, Sendable {
    public var id: String
    public var offset: Double?
    public var login: String
    public var displayName: String
    public var color: String
    public var badges: [ChatBadge]
    public var fragments: [ChatFragment]

    public init(
        id: String,
        offset: Double?,
        login: String,
        displayName: String,
        color: String,
        badges: [ChatBadge],
        fragments: [ChatFragment]
    ) {
        self.id = id
        self.offset = offset
        self.login = login
        self.displayName = displayName
        self.color = color
        self.badges = badges
        self.fragments = fragments
    }

    public var plainText: String {
        fragments.map { fragment in
            switch fragment {
            case .text(let text): return text
            case .twitchEmote(let code, _): return code
            case .thirdParty(let code, _, _): return code
            }
        }.joined()
    }
}

public struct VodChatPage: Sendable {
    public var messages: [ChatMessage]
    public var cursor: String?
    public var hasNextPage: Bool

    public init(messages: [ChatMessage], cursor: String?, hasNextPage: Bool) {
        self.messages = messages
        self.cursor = cursor
        self.hasNextPage = hasNextPage
    }
}

public struct EmoteInfo: Hashable, Codable, Sendable {
    public var code: String
    public var url: String
    public var zeroWidth: Bool
    public var provider: String

    public init(code: String, url: String, zeroWidth: Bool, provider: String) {
        self.code = code
        self.url = url
        self.zeroWidth = zeroWidth
        self.provider = provider
    }
}

public struct FavoriteChannel: Identifiable, Hashable, Codable, Sendable {
    public var id: String { login }
    public var login: String
    public var displayName: String
    public var profileImage: String

    public init(login: String, displayName: String, profileImage: String) {
        self.login = login.lowercased()
        self.displayName = displayName
        self.profileImage = profileImage
    }
}

public struct TwitchUser: Hashable, Codable, Sendable {
    public var id: String
    public var login: String
    public var displayName: String
    public var profileImage: String

    public init(id: String, login: String, displayName: String, profileImage: String) {
        self.id = id
        self.login = login
        self.displayName = displayName
        self.profileImage = profileImage
    }
}

public struct TwitchSession: Hashable, Codable, Sendable {
    public var user: TwitchUser
    public var accessToken: String
    public var refreshToken: String
    public var expiresAt: Date
    public var scopes: [String]

    public init(user: TwitchUser, accessToken: String, refreshToken: String, expiresAt: Date, scopes: [String]) {
        self.user = user
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAt = expiresAt
        self.scopes = scopes
    }

    public var isExpired: Bool {
        expiresAt <= Date().addingTimeInterval(30)
    }
}

public enum PlaybackTarget: Hashable, Sendable {
    case live(login: String)
    case vod(id: String)
    case archive(jobID: String, videoBytes: Int)
}

public struct PlaybackSource: Sendable {
    public var url: URL
    public var kind: String

    public init(url: URL, kind: String) {
        self.url = url
        self.kind = kind
    }
}

public struct ArchiveJob: Identifiable, Hashable, Codable, Sendable {
    public var id: String
    public var videoId: String
    public var login: String
    public var title: String
    public var durationSeconds: Int
    public var thumbnail: String
    public var ownerId: String
    public var status: String
    public var progress: Double
    public var detail: String
    public var error: String
    public var videoBytes: Int
    public var updatedAt: String

    public init(
        id: String,
        videoId: String,
        login: String,
        title: String,
        durationSeconds: Int,
        thumbnail: String,
        ownerId: String,
        status: String,
        progress: Double,
        detail: String,
        error: String,
        videoBytes: Int,
        updatedAt: String
    ) {
        self.id = id
        self.videoId = videoId
        self.login = login
        self.title = title
        self.durationSeconds = durationSeconds
        self.thumbnail = thumbnail
        self.ownerId = ownerId
        self.status = status
        self.progress = progress
        self.detail = detail
        self.error = error
        self.videoBytes = videoBytes
        self.updatedAt = updatedAt
    }
}

public struct ArchiveChapter: Identifiable, Hashable, Codable, Sendable {
    public var id: String
    public var startSeconds: Double
    public var title: String
    public var source: String

    public init(id: String, startSeconds: Double, title: String, source: String) {
        self.id = id
        self.startSeconds = startSeconds
        self.title = title
        self.source = source
    }
}

public struct ArchiveSearchHit: Identifiable, Hashable, Codable, Sendable {
    public var id: String
    public var jobId: String
    public var title: String
    public var login: String
    public var snippet: String
    public var offset: Double?

    public init(id: String, jobId: String, title: String, login: String, snippet: String, offset: Double?) {
        self.id = id
        self.jobId = jobId
        self.title = title
        self.login = login
        self.snippet = snippet
        self.offset = offset
    }
}

public struct PiStatus: Hashable, Codable, Sendable {
    public var online: Bool
    public var diskFreeBytes: Int64?
    public var diskTotalBytes: Int64?
    public var download: String?

    public init(online: Bool, diskFreeBytes: Int64? = nil, diskTotalBytes: Int64? = nil, download: String? = nil) {
        self.online = online
        self.diskFreeBytes = diskFreeBytes
        self.diskTotalBytes = diskTotalBytes
        self.download = download
    }
}

public enum FroschError: LocalizedError, Sendable {
    case missingConfiguration(String)
    case network(String)
    case twitch(String)
    case auth(String)
    case playback(String)
    case archive(String)

    public var errorDescription: String? {
        switch self {
        case .missingConfiguration(let text),
             .network(let text),
             .twitch(let text),
             .auth(let text),
             .playback(let text),
             .archive(let text):
            return text
        }
    }
}
