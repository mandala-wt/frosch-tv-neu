import Foundation

public actor TwitchGQLClient {
    public static let vodCommentsHash = "b70a3591ff0f4e0313d126c6a1502d79a1c02baebb288227c582044aa76adf6a"

    private var clientID: String
    private let session: URLSession

    public init(clientID: String, session: URLSession = .shared) {
        self.clientID = clientID
        self.session = session
    }

    public func updateClientID(_ clientID: String) {
        self.clientID = clientID
    }

    public func query<T: Decodable>(_ query: String, variables: [String: Any] = [:], as type: T.Type = T.self) async throws -> T {
        try await send(body: [
            "query": query,
            "variables": variables,
        ], as: type)
    }

    public func persisted<T: Decodable>(
        operationName: String,
        sha256Hash: String,
        variables: [String: Any],
        as type: T.Type = T.self
    ) async throws -> T {
        try await send(body: [
            "operationName": operationName,
            "variables": variables,
            "extensions": [
                "persistedQuery": [
                    "version": 1,
                    "sha256Hash": sha256Hash,
                ],
            ],
        ], as: type)
    }

    private func send<T: Decodable>(body: [String: Any], as type: T.Type) async throws -> T {
        guard !clientID.isEmpty else {
            throw FroschError.missingConfiguration("Twitch-GQL-Client-ID fehlt. Bitte in den Einstellungen eintragen.")
        }
        var request = URLRequest(url: URL(string: "https://gql.twitch.tv/gql")!)
        request.httpMethod = "POST"
        request.setValue(clientID, forHTTPHeaderField: "Client-Id")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw FroschError.twitch("Twitch antwortete nicht erfolgreich")
        }
        let envelope = try JSONDecoder().decode(GQLEnvelope<T>.self, from: data)
        if let message = envelope.errors?.first?.message, envelope.data == nil {
            throw FroschError.twitch(message)
        }
        guard let payload = envelope.data else {
            throw FroschError.twitch("Leere Twitch-Antwort")
        }
        return payload
    }

    private struct GQLEnvelope<T: Decodable>: Decodable {
        var data: T?
        var errors: [GQLError]?
    }

    private struct GQLError: Decodable {
        var message: String?
    }
}
