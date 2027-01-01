import Foundation

public struct AppConfig: Sendable, Equatable {
    public var twitchClientID: String
    public var twitchClientSecret: String
    public var gqlClientID: String
    public var oauthRedirectURI: String
    public var archiveBaseURL: String
    public var archiveAccessToken: String
    public var archiveGateHeaderName: String
    public var archiveGateHeaderValue: String

    public init(
        twitchClientID: String = "",
        twitchClientSecret: String = "",
        gqlClientID: String = "",
        oauthRedirectURI: String = "froschtv://oauth",
        archiveBaseURL: String = "",
        archiveAccessToken: String = "",
        archiveGateHeaderName: String = "",
        archiveGateHeaderValue: String = ""
    ) {
        self.twitchClientID = twitchClientID.trimmingCharacters(in: .whitespacesAndNewlines)
        self.twitchClientSecret = twitchClientSecret.trimmingCharacters(in: .whitespacesAndNewlines)
        self.gqlClientID = gqlClientID.trimmingCharacters(in: .whitespacesAndNewlines)
        self.oauthRedirectURI = oauthRedirectURI.trimmingCharacters(in: .whitespacesAndNewlines)
        self.archiveBaseURL = archiveBaseURL.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        self.archiveAccessToken = archiveAccessToken.trimmingCharacters(in: .whitespacesAndNewlines)
        self.archiveGateHeaderName = archiveGateHeaderName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.archiveGateHeaderValue = archiveGateHeaderValue.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var hasOAuthClient: Bool { !twitchClientID.isEmpty }
    public var hasGQLClient: Bool { !gqlClientID.isEmpty }
    public var hasArchive: Bool { URL(string: archiveBaseURL)?.scheme?.hasPrefix("http") == true }

    public static func fromBundle(_ bundle: Bundle = .main) -> AppConfig {
        func value(_ key: String) -> String {
            (bundle.object(forInfoDictionaryKey: key) as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        }
        return AppConfig(
            twitchClientID: value("TWITCH_CLIENT_ID"),
            twitchClientSecret: "",
            gqlClientID: value("TWITCH_GQL_CLIENT_ID"),
            oauthRedirectURI: value("TWITCH_REDIRECT_URI").isEmpty ? "froschtv://oauth" : value("TWITCH_REDIRECT_URI"),
            archiveBaseURL: value("FROSCHTV_ARCHIVE_BASE_URL")
        )
    }
}

public enum AppConfigStore {
    private static let defaultsKey = "froschtv.config.public"
    private static let secretAccount = "froschtv.config.secrets"

    public static func load(bundle: Bundle = .main, keychain: KeychainStore = .shared) -> AppConfig {
        var config = AppConfig.fromBundle(bundle)
        if let data = UserDefaults.standard.data(forKey: defaultsKey),
           let saved = try? JSONDecoder().decode(PublicConfig.self, from: data) {
            if !saved.twitchClientID.isEmpty { config.twitchClientID = saved.twitchClientID }
            if !saved.gqlClientID.isEmpty { config.gqlClientID = saved.gqlClientID }
            if !saved.oauthRedirectURI.isEmpty { config.oauthRedirectURI = saved.oauthRedirectURI }
            if !saved.archiveBaseURL.isEmpty { config.archiveBaseURL = saved.archiveBaseURL }
            if !saved.archiveGateHeaderName.isEmpty { config.archiveGateHeaderName = saved.archiveGateHeaderName }
        }
        if let data = keychain.data(for: secretAccount),
           let secrets = try? JSONDecoder().decode(SecretConfig.self, from: data) {
            config.twitchClientSecret = secrets.twitchClientSecret
            config.archiveAccessToken = secrets.archiveAccessToken
            config.archiveGateHeaderValue = secrets.archiveGateHeaderValue
        }
        return config
    }

    public static func save(_ config: AppConfig, keychain: KeychainStore = .shared) {
        let pub = PublicConfig(
            twitchClientID: config.twitchClientID,
            gqlClientID: config.gqlClientID,
            oauthRedirectURI: config.oauthRedirectURI,
            archiveBaseURL: config.archiveBaseURL,
            archiveGateHeaderName: config.archiveGateHeaderName
        )
        if let data = try? JSONEncoder().encode(pub) {
            UserDefaults.standard.set(data, forKey: defaultsKey)
        }
        let secrets = SecretConfig(
            twitchClientSecret: config.twitchClientSecret,
            archiveAccessToken: config.archiveAccessToken,
            archiveGateHeaderValue: config.archiveGateHeaderValue
        )
        if let data = try? JSONEncoder().encode(secrets) {
            keychain.set(data, for: secretAccount)
        }
    }

    private struct PublicConfig: Codable {
        var twitchClientID: String
        var gqlClientID: String
        var oauthRedirectURI: String
        var archiveBaseURL: String
        var archiveGateHeaderName: String
    }

    private struct SecretConfig: Codable {
        var twitchClientSecret: String
        var archiveAccessToken: String
        var archiveGateHeaderValue: String
    }
}
