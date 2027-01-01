import Foundation

public actor PlaybackResolver {
    private let gql: TwitchGQLClient
    private let session: URLSession

    public init(gql: TwitchGQLClient, session: URLSession = .shared) {
        self.gql = gql
        self.session = session
    }

    public func resolve(_ target: PlaybackTarget) async throws -> PlaybackSource {
        switch target {
        case .live(let login):
            let token = try await streamToken(login)
            let url = usherURL(kind: "live", id: login, token: token)
            try await assertPlaylist(url)
            return PlaybackSource(url: url, kind: "live")
        case .vod(let id):
            let token = try await videoToken(id)
            let url = usherURL(kind: "vod", id: id, token: token)
            try await assertPlaylist(url)
            return PlaybackSource(url: url, kind: "vod")
        case .archive:
            throw FroschError.playback("Archivwiedergabe läuft über den Pi-Archiv-Client")
        }
    }

    private struct Token: Decodable {
        var value: String?
        var signature: String?
    }

    private struct VideoTokenData: Decodable {
        var videoPlaybackAccessToken: Token?
    }

    private struct StreamTokenData: Decodable {
        var streamPlaybackAccessToken: Token?
    }

    private func videoToken(_ id: String) async throws -> Token {
        let data: VideoTokenData = try await gql.query(
            """
            query($id: ID!) {
              videoPlaybackAccessToken(id: $id, params: { platform: "web", playerBackend: "mediaplayer", playerType: "site" }) {
                value
                signature
              }
            }
            """,
            variables: ["id": id]
        )
        guard let token = data.videoPlaybackAccessToken, token.value != nil, token.signature != nil else {
            throw FroschError.playback("Für dieses Video gibt es keinen Wiedergabezugang")
        }
        return token
    }

    private func streamToken(_ login: String) async throws -> Token {
        let data: StreamTokenData = try await gql.query(
            """
            query($login: String!) {
              streamPlaybackAccessToken(channelName: $login, params: { platform: "web", playerBackend: "mediaplayer", playerType: "site" }) {
                value
                signature
              }
            }
            """,
            variables: ["login": login]
        )
        guard let token = data.streamPlaybackAccessToken, token.value != nil, token.signature != nil else {
            throw FroschError.playback("Für diesen Kanal gibt es keinen Wiedergabezugang")
        }
        return token
    }

    private func usherURL(kind: String, id: String, token: Token) -> URL {
        let base = kind == "vod"
            ? "https://usher.ttvnw.net/vod/\(id).m3u8"
            : "https://usher.ttvnw.net/api/channel/hls/\(id).m3u8"
        var components = URLComponents(string: base)!
        components.queryItems = [
            URLQueryItem(name: "allow_source", value: "true"),
            URLQueryItem(name: "player_backend", value: "mediaplayer"),
            URLQueryItem(name: "playlist_include_framerate", value: "true"),
            URLQueryItem(name: "sig", value: token.signature ?? ""),
            URLQueryItem(name: "token", value: token.value ?? ""),
        ]
        return components.url!
    }

    private func assertPlaylist(_ url: URL) async throws {
        var request = URLRequest(url: url)
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let text = String(decoding: data, as: UTF8.self)
        guard status == 200, text.contains("#EXTM3U") else {
            throw FroschError.playback("Twitch-Wiedergabeliste nicht erreichbar")
        }
    }
}
