import XCTest
@testable import FroschKit

final class CoreLogicTests: XCTestCase {
    func testIRCParserReadsPrivmsg() {
        let line = "@badge-info=;badges=broadcaster/1;color=#FF0000;display-name=Frosch;emotes=25:0-4;id=abc :frosch!frosch@frosch.tmi.twitch.tv PRIVMSG #kanal :Kappa hallo"
        let message = IRCParser.parsePrivmsg(line)
        XCTAssertEqual(message?.displayName, "Frosch")
        XCTAssertEqual(message?.login, "frosch")
        XCTAssertEqual(message?.color, "#FF0000")
        XCTAssertEqual(message?.fragments.first, .twitchEmote(code: "Kappa", id: "25"))
    }

    func testPlaybackRecoveryAlwaysShowsReload() {
        let policy = PlaybackRecoveryPolicy(maxAutomaticRetries: 1)
        let start = PlaybackRecoveryState(health: .playing)
        let (first, retry) = PlaybackRecovery.afterFailure(state: start, policy: policy, reason: "kaputt")
        XCTAssertTrue(retry)
        XCTAssertTrue(first.showReloadControl)
        let (second, retryAgain) = PlaybackRecovery.afterFailure(state: first, policy: policy, reason: "kaputt")
        XCTAssertFalse(retryAgain)
        XCTAssertTrue(second.showReloadControl)
        let (stall, _) = PlaybackRecovery.afterStall(state: start, policy: policy)
        XCTAssertTrue(stall.showReloadControl)
        XCTAssertEqual(stall.health, .stalled)
    }

    func testVODReplayShowsMessagesUpToPlayhead() async throws {
        let controller = VODReplayController { offset, cursor in
            if cursor != nil {
                return VodChatPage(messages: [], cursor: nil, hasNextPage: false)
            }
            let start = offset ?? 0
            let messages = (0..<5).map { index in
                ChatMessage(
                    id: "m\(start)-\(index)",
                    offset: Double(index),
                    login: "a",
                    displayName: "A",
                    color: "#fff",
                    badges: [],
                    fragments: [.text("x")]
                )
            }
            return VodChatPage(messages: messages, cursor: nil, hasNextPage: false)
        }
        let result = try await controller.visibleMessages(at: 2, delay: 0)
        XCTAssertEqual(result.messages.map(\.offset), [0, 1, 2])
        XCTAssertEqual(result.status, "Chat-Replay")
    }

    func testFavoritesTogglePersists() {
        let defaults = UserDefaults(suiteName: "froschtv-tests-\(UUID().uuidString)")!
        let store = FavoritesStore(defaults: defaults)
        let channel = FavoriteChannel(login: "Kanal", displayName: "Kanal", profileImage: "")
        _ = store.toggle(channel)
        XCTAssertTrue(store.isFavorite("kanal"))
        _ = store.toggle(channel)
        XCTAssertFalse(store.isFavorite("kanal"))
    }

    func testSessionStoreRoundtrip() {
        let store = MemorySessionStore()
        let session = TwitchSession(
            user: TwitchUser(id: "1", login: "simon", displayName: "Simon", profileImage: ""),
            accessToken: "access",
            refreshToken: "refresh",
            expiresAt: Date().addingTimeInterval(3600),
            scopes: ["user:read:follows"]
        )
        store.save(session)
        XCTAssertEqual(store.load()?.refreshToken, "refresh")
        store.clear()
        XCTAssertNil(store.load())
    }
}
