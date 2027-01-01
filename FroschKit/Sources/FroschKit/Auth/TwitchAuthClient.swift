import Foundation
import CryptoKit

public struct PKCEPair: Sendable {
    public var verifier: String
    public var challenge: String

    public static func make() -> PKCEPair {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let verifier = Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        let digest = SHA256.hash(data: Data(verifier.utf8))
        let challenge = Data(digest).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return PKCEPair(verifier: verifier, challenge: challenge)
    }
}

public struct DeviceCodeStart: Sendable {
    public var deviceCode: String
    public var userCode: String
    public var verificationURI: String
    public var interval: Int
    public var expiresIn: Int

    public init(deviceCode: String, userCode: String, verificationURI: String, interval: Int, expiresIn: Int) {
        self.deviceCode = deviceCode
        self.userCode = userCode
        self.verificationURI = verificationURI
        self.interval = interval
        self.expiresIn = expiresIn
    }
}

public actor TwitchAuthClient {
    public static let scopes = ["user:read:follows", "user:write:chat"]

    private let session: URLSession
    private let store: SessionPersisting
    private var config: AppConfig

    public init(config: AppConfig, store: SessionPersisting = KeychainSessionStore(), session: URLSession = .shared) {
        self.config = config
        self.store = store
        self.session = session
    }

    public func updateConfig(_ config: AppConfig) {
        self.config = config
    }

    public func currentSession() -> TwitchSession? {
        store.load()
    }

    public func restore() async -> TwitchSession? {
        guard var current = store.load() else { return nil }
        if current.isExpired {
            do {
                current = try await refresh(current)
            } catch {
                DiagnosticRingBuffer.shared.record(category: "auth", message: "Sitzung konnte nicht erneuert werden")
                return current.isExpired ? nil : current
            }
        }
        return current
    }

    public func authorizeURL(state: String, pkce: PKCEPair) throws -> URL {
        guard config.hasOAuthClient else {
            throw FroschError.missingConfiguration("Twitch-Client-ID fehlt. Bitte in den Einstellungen eintragen.")
        }
        var components = URLComponents(string: "https://id.twitch.tv/oauth2/authorize")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: config.twitchClientID),
            URLQueryItem(name: "redirect_uri", value: config.oauthRedirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: Self.scopes.joined(separator: " ")),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge", value: pkce.challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
        ]
        guard let url = components.url else { throw FroschError.auth("Anmelde-URL ungültig") }
        return url
    }

    public func exchangeCode(_ code: String, verifier: String) async throws -> TwitchSession {
        var body = [
            "client_id": config.twitchClientID,
            "code": code,
            "grant_type": "authorization_code",
            "redirect_uri": config.oauthRedirectURI,
            "code_verifier": verifier,
        ]
        if !config.twitchClientSecret.isEmpty {
            body["client_secret"] = config.twitchClientSecret
        }
        let token = try await tokenRequest(body)
        let user = try await fetchUser(accessToken: token.accessToken)
        let session = TwitchSession(
            user: user,
            accessToken: token.accessToken,
            refreshToken: token.refreshToken,
            expiresAt: Date().addingTimeInterval(TimeInterval(max(60, token.expiresIn - 60))),
            scopes: token.scopes
        )
        store.save(session)
        DiagnosticRingBuffer.shared.record(category: "auth", message: "Twitch-Anmeldung gespeichert")
        return session
    }

    public func startDeviceCode() async throws -> DeviceCodeStart {
        guard config.hasOAuthClient else {
            throw FroschError.missingConfiguration("Twitch-Client-ID fehlt. Bitte in den Einstellungen eintragen.")
        }
        var request = URLRequest(url: URL(string: "https://id.twitch.tv/oauth2/device")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = form([
            "client_id": config.twitchClientID,
            "scopes": Self.scopes.joined(separator: " "),
        ])
        let (data, response) = try await session.data(for: request)
        try throwIfNeeded(response, data: data, fallback: "Geräteanmeldung fehlgeschlagen")
        let payload = try JSONDecoder().decode(DevicePayload.self, from: data)
        return DeviceCodeStart(
            deviceCode: payload.device_code,
            userCode: payload.user_code,
            verificationURI: payload.verification_uri,
            interval: payload.interval ?? 5,
            expiresIn: payload.expires_in ?? 1800
        )
    }

    public func pollDeviceCode(_ deviceCode: String) async throws -> TwitchSession? {
        var body = [
            "client_id": config.twitchClientID,
            "device_code": deviceCode,
            "grant_type": "urn:ietf:params:oauth:grant-type:device_code",
        ]
        if !config.twitchClientSecret.isEmpty {
            body["client_secret"] = config.twitchClientSecret
        }
        do {
            let token = try await tokenRequest(body)
            let user = try await fetchUser(accessToken: token.accessToken)
            let session = TwitchSession(
                user: user,
                accessToken: token.accessToken,
                refreshToken: token.refreshToken,
                expiresAt: Date().addingTimeInterval(TimeInterval(max(60, token.expiresIn - 60))),
                scopes: token.scopes
            )
            store.save(session)
            DiagnosticRingBuffer.shared.record(category: "auth", message: "Twitch-Geräteanmeldung gespeichert")
            return session
        } catch let error as FroschError {
            let text = error.localizedDescription.lowercased()
            if text.contains("authorization_pending") || text.contains("pending") || text.contains("slow_down") {
                return nil
            }
            throw error
        }
    }

    public func refresh(_ current: TwitchSession) async throws -> TwitchSession {
        var body = [
            "client_id": config.twitchClientID,
            "grant_type": "refresh_token",
            "refresh_token": current.refreshToken,
        ]
        if !config.twitchClientSecret.isEmpty {
            body["client_secret"] = config.twitchClientSecret
        }
        let token = try await tokenRequest(body)
        let next = TwitchSession(
            user: current.user,
            accessToken: token.accessToken,
            refreshToken: token.refreshToken.isEmpty ? current.refreshToken : token.refreshToken,
            expiresAt: Date().addingTimeInterval(TimeInterval(max(60, token.expiresIn - 60))),
            scopes: token.scopes.isEmpty ? current.scopes : token.scopes
        )
        store.save(next)
        DiagnosticRingBuffer.shared.record(category: "auth", message: "Twitch-Sitzung erneuert")
        return next
    }

    public func logout() {
        store.clear()
        DiagnosticRingBuffer.shared.record(category: "auth", message: "Twitch-Abmeldung")
    }

    public func validSession() async throws -> TwitchSession {
        guard var current = store.load() else {
            throw FroschError.auth("Nicht bei Twitch angemeldet")
        }
        if current.isExpired {
            current = try await refresh(current)
        }
        return current
    }

    private struct TokenBits {
        var accessToken: String
        var refreshToken: String
        var expiresIn: Int
        var scopes: [String]
    }

    private func tokenRequest(_ fields: [String: String]) async throws -> TokenBits {
        var request = URLRequest(url: URL(string: "https://id.twitch.tv/oauth2/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = form(fields)
        let (data, response) = try await session.data(for: request)
        let payload = (try? JSONDecoder().decode(TokenPayload.self, from: data)) ?? TokenPayload()
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            let message = payload.message ?? payload.error_description ?? payload.error ?? "Twitch-Anmeldung fehlgeschlagen"
            throw FroschError.auth(message)
        }
        guard let access = payload.access_token, let expires = payload.expires_in else {
            throw FroschError.auth(payload.message ?? "Twitch-Anmeldung fehlgeschlagen")
        }
        return TokenBits(
            accessToken: access,
            refreshToken: payload.refresh_token ?? "",
            expiresIn: expires,
            scopes: payload.scope ?? []
        )
    }

    private func fetchUser(accessToken: String) async throws -> TwitchUser {
        var request = URLRequest(url: URL(string: "https://api.twitch.tv/helix/users")!)
        request.setValue(config.twitchClientID, forHTTPHeaderField: "Client-Id")
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await session.data(for: request)
        try throwIfNeeded(response, data: data, fallback: "Twitch-Profil konnte nicht geladen werden")
        let payload = try JSONDecoder().decode(HelixUsers.self, from: data)
        guard let user = payload.data.first else { throw FroschError.auth("Twitch-Profil fehlt") }
        return TwitchUser(
            id: user.id,
            login: user.login,
            displayName: user.display_name,
            profileImage: user.profile_image_url ?? ""
        )
    }

    private func form(_ fields: [String: String]) -> Data {
        let allowed = CharacterSet.urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&=+"))
        let body = fields.map { key, value in
            let encoded = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
            return "\(key)=\(encoded)"
        }.joined(separator: "&")
        return Data(body.utf8)
    }

    private func throwIfNeeded(_ response: URLResponse, data: Data, fallback: String) throws {
        guard let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) else { return }
        let payload = try? JSONDecoder().decode(TokenPayload.self, from: data)
        throw FroschError.auth(payload?.message ?? fallback)
    }

    private struct TokenPayload: Decodable {
        var access_token: String?
        var refresh_token: String?
        var expires_in: Int?
        var scope: [String]?
        var error: String?
        var error_description: String?
        var message: String?
    }

    private struct DevicePayload: Decodable {
        var device_code: String
        var user_code: String
        var verification_uri: String
        var interval: Int?
        var expires_in: Int?
    }

    private struct HelixUsers: Decodable {
        var data: [HelixUser]
    }

    private struct HelixUser: Decodable {
        var id: String
        var login: String
        var display_name: String
        var profile_image_url: String?
    }
}
