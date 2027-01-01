import Foundation

public actor TwitchCatalog {
    private let gql: TwitchGQLClient

    public init(gql: TwitchGQLClient) {
        self.gql = gql
    }

    public func loadHome() async throws -> HomeCatalog {
        let data: HomeData = try await gql.query(Self.homeQuery)
        return HomeCatalog(
            german: data.german.edges.compactMap { Self.streamCard($0.node) },
            english: data.english.edges.compactMap { Self.streamCard($0.node) },
            top: data.top.edges.compactMap { Self.streamCard($0.node) }
        )
    }

    public func searchChannels(_ query: String) async throws -> [ChannelHit] {
        let data: SearchData = try await gql.query(Self.searchQuery, variables: ["query": query])
        var hits = (data.searchFor?.channels?.items ?? []).compactMap { item -> ChannelHit? in
            guard let login = item.login, !login.isEmpty else { return nil }
            return ChannelHit(
                id: item.id ?? login,
                login: login,
                displayName: item.displayName ?? login,
                profileImage: item.profileImageURL ?? "",
                live: item.stream != nil,
                viewers: item.stream?.viewersCount ?? 0,
                title: item.stream?.title ?? "",
                game: item.stream?.game?.name ?? "",
                thumbnail: item.stream?.previewImageURL ?? ""
            )
        }
        let exact = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if exact.range(of: #"^[a-z0-9_]{3,25}$"#, options: .regularExpression) != nil,
           !hits.contains(where: { $0.login == exact }),
           let channel = try? await loadChannel(exact) {
            hits.insert(
                ChannelHit(
                    id: channel.id,
                    login: channel.login,
                    displayName: channel.displayName,
                    profileImage: channel.profileImage,
                    live: channel.live != nil,
                    viewers: channel.live?.viewers ?? 0,
                    title: channel.live?.title ?? "",
                    game: channel.live?.game ?? "",
                    thumbnail: channel.live?.thumbnail ?? ""
                ),
                at: 0
            )
        }
        return hits
    }

    public func loadChannel(_ login: String) async throws -> ChannelPage? {
        let data: ChannelData = try await gql.query(Self.channelQuery, variables: ["login": login])
        guard let user = data.user else { return nil }
        let live: StreamCard?
        if let stream = user.stream {
            live = StreamCard(
                id: user.id,
                login: user.login,
                displayName: user.displayName ?? user.login,
                title: stream.title ?? "Live",
                viewers: stream.viewersCount ?? 0,
                game: stream.game?.name ?? "",
                thumbnail: stream.previewImageURL ?? "https://static-cdn.jtvnw.net/previews-ttv/live_user_\(user.login)-640x360.jpg",
                profileImage: user.profileImageURL ?? "",
                startedAt: stream.createdAt ?? ""
            )
        } else {
            live = nil
        }
        return ChannelPage(
            id: user.id,
            login: user.login,
            displayName: user.displayName ?? user.login,
            description: user.description ?? "",
            profileImage: user.profileImageURL ?? "",
            followers: user.followers?.totalCount ?? 0,
            live: live,
            archives: (user.archives?.edges ?? []).map { Self.videoCard($0.node) },
            highlights: (user.highlights?.edges ?? []).map { Self.videoCard($0.node) }
        )
    }

    public func loadChannels(logins: [String]) async throws -> [ChannelHit] {
        let unique = Array(Set(logins.map { $0.lowercased() })).filter {
            $0.range(of: #"^[a-z0-9_]{3,25}$"#, options: .regularExpression) != nil
        }.prefix(100)
        guard !unique.isEmpty else { return [] }
        let data: UsersData = try await gql.query(Self.usersQuery, variables: ["logins": Array(unique)])
        return (data.users ?? []).compactMap { user in
            guard let user, let login = user.login else { return nil }
            return ChannelHit(
                id: user.id ?? login,
                login: login,
                displayName: user.displayName ?? login,
                profileImage: user.profileImageURL ?? "",
                live: user.stream != nil,
                viewers: user.stream?.viewersCount ?? 0,
                title: user.stream?.title ?? "",
                game: user.stream?.game?.name ?? "",
                thumbnail: user.stream?.previewImageURL
                    ?? (user.stream == nil ? "" : "https://static-cdn.jtvnw.net/previews-ttv/live_user_\(login)-640x360.jpg"),
                startedAt: user.stream?.createdAt ?? ""
            )
        }
    }

    public func loadVideo(_ id: String) async throws -> VideoPage? {
        let data: VideoData = try await gql.query(Self.videoQuery, variables: ["id": id])
        guard let video = data.video, let owner = video.owner, let login = owner.login else { return nil }
        return VideoPage(
            id: video.id ?? id,
            title: video.title ?? "Aufzeichnung",
            lengthSeconds: video.lengthSeconds ?? 0,
            publishedAt: video.publishedAt ?? "",
            views: video.viewCount ?? 0,
            thumbnail: video.previewThumbnailURL ?? "",
            owner: ChannelHit(
                id: owner.id ?? login,
                login: login,
                displayName: owner.displayName ?? login,
                profileImage: owner.profileImageURL ?? "",
                live: false,
                viewers: 0,
                title: "",
                game: "",
                thumbnail: ""
            )
        )
    }

    public func loadVodChat(videoID: String, offset: Int?, cursor: String?) async throws -> VodChatPage {
        var variables: [String: Any] = ["videoID": videoID]
        if let cursor {
            variables["cursor"] = cursor
        } else {
            variables["contentOffsetSeconds"] = offset ?? 0
        }
        let data: CommentsData = try await gql.persisted(
            operationName: "VideoCommentsByOffsetOrCursor",
            sha256Hash: TwitchGQLClient.vodCommentsHash,
            variables: variables
        )
        let edges = data.video?.comments?.edges ?? []
        let messages = edges.map { Self.comment($0.node) }
        let lastCursor = edges.last?.cursor
        return VodChatPage(
            messages: messages,
            cursor: lastCursor,
            hasNextPage: (data.video?.comments?.pageInfo?.hasNextPage ?? false) && lastCursor != nil
        )
    }

    private static func streamCard(_ node: StreamNode) -> StreamCard? {
        guard let login = node.broadcaster?.login else { return nil }
        return StreamCard(
            id: node.id ?? login,
            login: login,
            displayName: node.broadcaster?.displayName ?? login,
            title: node.title ?? "Live",
            viewers: node.viewersCount ?? 0,
            game: node.game?.name ?? "",
            thumbnail: node.previewImageURL ?? "https://static-cdn.jtvnw.net/previews-ttv/live_user_\(login)-960x540.jpg",
            profileImage: node.broadcaster?.profileImageURL ?? "",
            startedAt: node.createdAt ?? ""
        )
    }

    private static func videoCard(_ node: VideoNode) -> VideoCard {
        VideoCard(
            id: node.id ?? UUID().uuidString,
            title: node.title ?? "Aufzeichnung",
            lengthSeconds: node.lengthSeconds ?? 0,
            publishedAt: node.publishedAt ?? "",
            views: node.viewCount ?? 0,
            thumbnail: node.previewThumbnailURL ?? "",
            type: node.broadcastType ?? "ARCHIVE"
        )
    }

    private static func comment(_ node: CommentNode) -> ChatMessage {
        let login = node.commenter?.login ?? "unbekannt"
        let fragments: [ChatFragment] = (node.message?.fragments ?? []).compactMap { fragment in
            if let id = fragment.emote?.emoteID, !id.isEmpty {
                return .twitchEmote(code: fragment.text ?? "", id: id)
            }
            if let text = fragment.text, !text.isEmpty {
                return .text(text)
            }
            return nil
        }
        return ChatMessage(
            id: node.id ?? UUID().uuidString,
            offset: node.contentOffsetSeconds ?? 0,
            login: login,
            displayName: node.commenter?.displayName ?? login,
            color: node.message?.userColor ?? "#d6dbe3",
            badges: (node.message?.userBadges ?? []).compactMap { badge in
                guard let set = badge.setID else { return nil }
                return ChatBadge(set: set, version: badge.version ?? "1")
            },
            fragments: fragments
        )
    }

    private static let streamFields = """
      id
      title
      viewersCount
      previewImageURL(width: 960, height: 540)
      createdAt
      broadcaster { id login displayName profileImageURL(width: 70) }
      game { name }
    """

    private static var homeQuery: String {
        """
        query Home {
          german: streams(first: 24, options: { broadcasterLanguages: [DE], sort: VIEWER_COUNT }) {
            edges { node { \(streamFields) } }
          }
          english: streams(first: 24, options: { broadcasterLanguages: [EN], sort: VIEWER_COUNT }) {
            edges { node { \(streamFields) } }
          }
          top: streams(first: 24, options: { sort: VIEWER_COUNT }) {
            edges { node { \(streamFields) } }
          }
        }
        """
    }

    private static let searchQuery = """
    query Search($query: String!) {
      searchFor(userQuery: $query, platform: "web") {
        channels {
          items {
            id
            login
            displayName
            profileImageURL(width: 70)
            stream {
              viewersCount
              title
              previewImageURL(width: 640, height: 360)
              game { name }
            }
          }
        }
      }
    }
    """

    private static let channelQuery = """
    query Channel($login: String!) {
      user(login: $login) {
        id
        login
        displayName
        description
        profileImageURL(width: 150)
        followers { totalCount }
        stream {
          title
          viewersCount
          createdAt
          game { name }
          previewImageURL(width: 640, height: 360)
        }
        archives: videos(first: 30, type: ARCHIVE, sort: TIME) {
          edges { node { id title lengthSeconds publishedAt viewCount previewThumbnailURL(width: 320, height: 180) broadcastType } }
        }
        highlights: videos(first: 20, type: HIGHLIGHT, sort: TIME) {
          edges { node { id title lengthSeconds publishedAt viewCount previewThumbnailURL(width: 320, height: 180) broadcastType } }
        }
      }
    }
    """

    private static let usersQuery = """
    query($logins: [String!]) {
      users(logins: $logins) {
        id
        login
        displayName
        profileImageURL(width: 70)
        stream {
          title
          viewersCount
          previewImageURL(width: 640, height: 360)
          createdAt
          game { name }
        }
      }
    }
    """

    private static let videoQuery = """
    query Video($id: ID!) {
      video(id: $id) {
        id
        title
        lengthSeconds
        publishedAt
        viewCount
        previewThumbnailURL(width: 640, height: 360)
        owner { id login displayName profileImageURL(width: 70) }
      }
    }
    """

    private struct HomeData: Decodable {
        var german: StreamConnection
        var english: StreamConnection
        var top: StreamConnection
    }
    private struct StreamConnection: Decodable { var edges: [StreamEdge] }
    private struct StreamEdge: Decodable { var node: StreamNode }
    private struct StreamNode: Decodable {
        var id: String?
        var title: String?
        var viewersCount: Int?
        var previewImageURL: String?
        var createdAt: String?
        var broadcaster: Broadcaster?
        var game: Game?
    }
    private struct Broadcaster: Decodable {
        var id: String?
        var login: String?
        var displayName: String?
        var profileImageURL: String?
    }
    private struct Game: Decodable { var name: String? }
    private struct SearchData: Decodable { var searchFor: SearchFor? }
    private struct SearchFor: Decodable { var channels: SearchChannels? }
    private struct SearchChannels: Decodable { var items: [SearchItem]? }
    private struct SearchItem: Decodable {
        var id: String?
        var login: String?
        var displayName: String?
        var profileImageURL: String?
        var stream: SearchStream?
    }
    private struct SearchStream: Decodable {
        var viewersCount: Int?
        var title: String?
        var previewImageURL: String?
        var game: Game?
    }
    private struct ChannelData: Decodable { var user: ChannelUser? }
    private struct ChannelUser: Decodable {
        var id: String
        var login: String
        var displayName: String?
        var description: String?
        var profileImageURL: String?
        var followers: Followers?
        var stream: ChannelStream?
        var archives: VideoConnection?
        var highlights: VideoConnection?
    }
    private struct Followers: Decodable { var totalCount: Int? }
    private struct ChannelStream: Decodable {
        var title: String?
        var viewersCount: Int?
        var createdAt: String?
        var game: Game?
        var previewImageURL: String?
    }
    private struct VideoConnection: Decodable { var edges: [VideoEdge]? }
    private struct VideoEdge: Decodable { var node: VideoNode }
    private struct VideoNode: Decodable {
        var id: String?
        var title: String?
        var lengthSeconds: Int?
        var publishedAt: String?
        var viewCount: Int?
        var previewThumbnailURL: String?
        var broadcastType: String?
    }
    private struct UsersData: Decodable { var users: [UserNode?]? }
    private struct UserNode: Decodable {
        var id: String?
        var login: String?
        var displayName: String?
        var profileImageURL: String?
        var stream: ChannelStream?
    }
    private struct VideoData: Decodable { var video: VideoDetail? }
    private struct VideoDetail: Decodable {
        var id: String?
        var title: String?
        var lengthSeconds: Int?
        var publishedAt: String?
        var viewCount: Int?
        var previewThumbnailURL: String?
        var owner: Broadcaster?
    }
    private struct CommentsData: Decodable { var video: CommentVideo? }
    private struct CommentVideo: Decodable { var comments: CommentConnection? }
    private struct CommentConnection: Decodable {
        var edges: [CommentEdge]?
        var pageInfo: PageInfo?
    }
    private struct CommentEdge: Decodable {
        var cursor: String?
        var node: CommentNode
    }
    private struct PageInfo: Decodable { var hasNextPage: Bool? }
    private struct CommentNode: Decodable {
        var id: String?
        var contentOffsetSeconds: Double?
        var commenter: Commenter?
        var message: CommentMessage?
    }
    private struct Commenter: Decodable {
        var login: String?
        var displayName: String?
    }
    private struct CommentMessage: Decodable {
        var userColor: String?
        var userBadges: [CommentBadge]?
        var fragments: [CommentFragment]?
    }
    private struct CommentBadge: Decodable {
        var setID: String?
        var version: String?
    }
    private struct CommentFragment: Decodable {
        var text: String?
        var emote: CommentEmote?
    }
    private struct CommentEmote: Decodable { var emoteID: String? }
}
