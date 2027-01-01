import Foundation

public actor HelixClient {
    private var config: AppConfig
    private let auth: TwitchAuthClient
    private let session: URLSession

    public init(config: AppConfig, auth: TwitchAuthClient, session: URLSession = .shared) {
        self.config = config
        self.auth = auth
        self.session = session
    }

    public func updateConfig(_ config: AppConfig) {
        self.config = config
    }

    public func followedChannels() async throws -> [ChannelHit] {
        let current = try await auth.validSession()
        var components = URLComponents(string: "https://api.twitch.tv/helix/channels/followed")!
        components.queryItems = [
            URLQueryItem(name: "user_id", value: current.user.id),
            URLQueryItem(name: "first", value: "100"),
        ]
        let payload: FollowedPayload = try await get(components.url!, session: current)
        return payload.data.map { item in
            ChannelHit(
                id: item.broadcaster_id,
                login: item.broadcaster_login,
                displayName: item.broadcaster_name,
                profileImage: "",
                live: false,
                viewers: 0,
                title: "",
                game: "",
                thumbnail: ""
            )
        }
    }

    public func sendChat(broadcasterID: String, message: String) async throws {
        let current = try await auth.validSession()
        var request = URLRequest(url: URL(string: "https://api.twitch.tv/helix/chat/messages")!)
        request.httpMethod = "POST"
        request.setValue(config.twitchClientID, forHTTPHeaderField: "Client-Id")
        request.setValue("Bearer \(current.accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "broadcaster_id": broadcasterID,
            "sender_id": current.user.id,
            "message": message,
        ])
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw FroschError.twitch("Chatnachricht konnte nicht gesendet werden")
        }
        _ = data
        DiagnosticRingBuffer.shared.record(category: "chat", message: "Eigene Chatnachricht gesendet")
    }

    private func get<T: Decodable>(_ url: URL, session current: TwitchSession) async throws -> T {
        var request = URLRequest(url: url)
        request.setValue(config.twitchClientID, forHTTPHeaderField: "Client-Id")
        request.setValue("Bearer \(current.accessToken)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw FroschError.twitch("Twitch-Folgen konnten nicht geladen werden")
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    private struct FollowedPayload: Decodable {
        var data: [Followed]
    }

    private struct Followed: Decodable {
        var broadcaster_id: String
        var broadcaster_login: String
        var broadcaster_name: String
    }
}
