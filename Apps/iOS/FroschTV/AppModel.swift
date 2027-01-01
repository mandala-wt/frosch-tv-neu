import Foundation
import SwiftUI
import AuthenticationServices
import FroschKit
import UIKit

@MainActor
final class AppModel: ObservableObject {
    @Published var config: AppConfig
    @Published var settings: AppSettings
    @Published var session: TwitchSession?
    @Published var home = HomeCatalog(german: [], english: [], top: [])
    @Published var favorites: [FavoriteChannel] = []
    @Published var follows: [ChannelHit] = []
    @Published var recent: [RecentChannel] = []
    @Published var progress: [WatchProgress] = []
    @Published var archiveJobs: [ArchiveJob] = []
    @Published var piStatus = PiStatus(online: false)
    @Published var homeError = ""
    @Published var loadingHome = false
    @Published var searchHistory: [String] = []
    @Published var deviceCode: DeviceCodeStart?
    @Published var authMessage = ""

    let playback = PlaybackSession()
    private var gql: TwitchGQLClient
    private var catalog: TwitchCatalog
    private var resolver: PlaybackResolver
    private var auth: TwitchAuthClient
    private var helix: HelixClient
    private var archive: PiArchiveClient
    private var pkce: PKCEPair?
    private var oauthState = ""
    private var authPresenter = AuthPresenter()

    var accent: Color { FroschTheme.accent(settings.accent, theme: settings.theme) }

    init() {
        let config = AppConfigStore.load()
        self.config = config
        self.settings = SettingsStore.shared.load()
        self.gql = TwitchGQLClient(clientID: config.gqlClientID)
        self.catalog = TwitchCatalog(gql: gql)
        self.resolver = PlaybackResolver(gql: gql)
        self.auth = TwitchAuthClient(config: config)
        self.helix = HelixClient(config: config, auth: auth)
        self.archive = PiArchiveClient(config: config)
        playback.configure(resolver: resolver, archive: archive)
        refreshLocal()
        DiagnosticRingBuffer.shared.record(category: "app", message: "App gestartet")
        Task { await bootstrap() }
    }

    func bootstrap() async {
        session = await auth.restore()
        await refreshHome()
        await refreshFollows()
        await refreshArchive()
    }

    func refreshLocal() {
        favorites = FavoritesStore.shared.load()
        recent = RecentStore.shared.load()
        progress = ProgressStore.shared.load()
        searchHistory = SearchHistoryStore.shared.load()
        settings = SettingsStore.shared.load()
    }

    func saveSettings(_ settings: AppSettings) {
        self.settings = settings
        SettingsStore.shared.save(settings)
        DiagnosticRingBuffer.shared.record(category: "einstellungen", message: "Einstellungen geändert")
    }

    func saveConfig(_ config: AppConfig) async {
        self.config = config
        AppConfigStore.save(config)
        await gql.updateClientID(config.gqlClientID)
        await auth.updateConfig(config)
        await helix.updateConfig(config)
        await archive.updateConfig(config)
        DiagnosticRingBuffer.shared.record(category: "einstellungen", message: "Zugangsdaten aktualisiert")
        await refreshHome()
        await refreshArchive()
    }

    func refreshHome() async {
        loadingHome = true
        defer { loadingHome = false }
        do {
            home = try await catalog.loadHome()
            homeError = ""
        } catch {
            homeError = error.localizedDescription
            DiagnosticRingBuffer.shared.record(category: "katalog", message: "Startseite fehlgeschlagen")
        }
        refreshLocal()
    }

    func refreshFollows() async {
        guard session != nil else {
            follows = []
            return
        }
        do {
            let raw = try await helix.followedChannels()
            follows = try await catalog.loadChannels(logins: raw.map(\.login))
            follows.sort { lhs, rhs in
                if lhs.live != rhs.live { return lhs.live && !rhs.live }
                if lhs.viewers != rhs.viewers { return lhs.viewers > rhs.viewers }
                return lhs.displayName.localizedCompare(rhs.displayName) == .orderedAscending
            }
        } catch {
            DiagnosticRingBuffer.shared.record(category: "folgen", message: "Folgen konnten nicht geladen werden")
        }
    }

    func refreshArchive() async {
        guard config.hasArchive else {
            archiveJobs = []
            piStatus = PiStatus(online: false)
            return
        }
        do {
            let result = try await archive.list()
            archiveJobs = result.jobs
            piStatus = result.pi
        } catch {
            piStatus = PiStatus(online: false)
            DiagnosticRingBuffer.shared.record(category: "archiv", message: "Archivliste fehlgeschlagen")
        }
    }

    func toggleFavorite(_ channel: FavoriteChannel) {
        favorites = FavoritesStore.shared.toggle(channel)
    }

    func search(_ query: String) async throws -> [ChannelHit] {
        SearchHistoryStore.shared.remember(query)
        searchHistory = SearchHistoryStore.shared.load()
        DiagnosticRingBuffer.shared.record(category: "suche", message: "Suche ausgeführt")
        return try await catalog.searchChannels(query)
    }

    func searchArchive(_ query: String) async -> [ArchiveSearchHit] {
        (try? await archive.search(query)) ?? []
    }

    func loadChannel(_ login: String) async throws -> ChannelPage? {
        try await catalog.loadChannel(login)
    }

    func loadVideo(_ id: String) async throws -> VideoPage? {
        try await catalog.loadVideo(id)
    }

    func saveToArchive(videoID: String) async throws {
        _ = try await archive.save(videoID: videoID)
        await refreshArchive()
    }

    func deleteArchive(id: String) async throws {
        try await archive.delete(id: id)
        await refreshArchive()
    }

    func archiveJob(id: String) async throws -> ArchiveJob {
        try await archive.job(id: id)
    }

    func archiveChapters(id: String) async -> [ArchiveChapter] {
        (try? await archive.chapters(id: id)) ?? []
    }

    func makeLiveChat(login: String) -> LiveChatClient {
        LiveChatClient(login: login)
    }

    func makeVodReplay(videoID: String) -> VODReplayController {
        VODReplayController { [catalog] offset, cursor in
            try await catalog.loadVodChat(videoID: videoID, offset: offset, cursor: cursor)
        }
    }

    func makeArchiveReplay(jobID: String) -> VODReplayController {
        VODReplayController { [archive] offset, cursor in
            try await archive.chat(id: jobID, offset: offset, cursor: cursor)
        }
    }

    func loadEmotes(userID: String, login: String) async -> [String: EmoteInfo] {
        await EmoteCatalog().load(userID: userID, login: login)
    }

    func sendChat(broadcasterID: String, message: String) async throws {
        try await helix.sendChat(broadcasterID: broadcasterID, message: message)
    }

    func startBrowserLogin() async {
        do {
            let pair = PKCEPair.make()
            pkce = pair
            oauthState = UUID().uuidString
            let url = try await auth.authorizeURL(state: oauthState, pkce: pair)
            authMessage = ""
            let callback = try await authPresenter.start(url: url, scheme: URL(string: config.oauthRedirectURI)?.scheme ?? "froschtv")
            await handleOAuthRedirect(callback)
        } catch {
            authMessage = error.localizedDescription
            DiagnosticRingBuffer.shared.record(category: "auth", message: "Browser-Anmeldung abgebrochen")
        }
    }

    func startDeviceLogin() async {
        do {
            deviceCode = try await auth.startDeviceCode()
            authMessage = "Code auf twitch.tv/activate eingeben"
            await pollDeviceLogin()
        } catch {
            authMessage = error.localizedDescription
        }
    }

    func pollDeviceLogin() async {
        guard let deviceCode else { return }
        let deadline = Date().addingTimeInterval(TimeInterval(deviceCode.expiresIn))
        while Date() < deadline {
            try? await Task.sleep(nanoseconds: UInt64(max(deviceCode.interval, 5)) * 1_000_000_000)
            do {
                if let session = try await auth.pollDeviceCode(deviceCode.deviceCode) {
                    self.session = session
                    self.deviceCode = nil
                    authMessage = ""
                    await refreshFollows()
                    return
                }
            } catch {
                authMessage = error.localizedDescription
                return
            }
        }
        authMessage = "Gerätecode abgelaufen"
    }

    func handleOAuthRedirect(_ url: URL) async {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
        let items = components.queryItems ?? []
        let state = items.first(where: { $0.name == "state" })?.value
        let code = items.first(where: { $0.name == "code" })?.value
        guard let code, let pkce, state == oauthState else { return }
        do {
            session = try await auth.exchangeCode(code, verifier: pkce.verifier)
            authMessage = ""
            await refreshFollows()
        } catch {
            authMessage = error.localizedDescription
        }
    }

    func logout() async {
        await auth.logout()
        session = nil
        follows = []
    }

    func appVersion() -> (String, String) {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return (version, build)
    }
}

final class AuthPresenter: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var session: ASWebAuthenticationSession?

    func start(url: URL, scheme: String) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: scheme) { callback, error in
                if let callback {
                    continuation.resume(returning: callback)
                } else {
                    continuation.resume(throwing: error ?? FroschError.auth("Anmeldung abgebrochen"))
                }
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = false
            self.session = session
            session.start()
        }
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow } ?? ASPresentationAnchor()
    }
}
