import Foundation

public actor EmoteCatalog {
    private let session: URLSession
    private var cache: [String: (expires: Date, emotes: [EmoteInfo])] = [:]

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func load(userID: String, login: String) async -> [String: EmoteInfo] {
        async let ffzGlobal = loadSafe { try await self.loadFfzGlobal() }
        async let bttvGlobal = loadSafe { try await self.loadBttvGlobal() }
        async let sevenGlobal = loadSafe { try await self.loadSevenGlobal() }
        async let ffzChannel = loadSafe { try await self.loadFfzChannel(login) }
        async let bttvChannel = loadSafe { try await self.loadBttvChannel(userID) }
        async let sevenChannel = loadSafe { try await self.loadSevenChannel(userID) }
        let groups = await [ffzGlobal, bttvGlobal, sevenGlobal, ffzChannel, bttvChannel, sevenChannel]
        var map: [String: EmoteInfo] = [:]
        for group in groups {
            for emote in group {
                map[emote.code] = emote
            }
        }
        return map
    }

    public func apply(to fragments: [ChatFragment], emotes: [String: EmoteInfo]) -> [ChatFragment] {
        var output: [ChatFragment] = []
        for fragment in fragments {
            switch fragment {
            case .text(let text):
                output.append(contentsOf: split(text, emotes: emotes))
            default:
                output.append(fragment)
            }
        }
        return output
    }

    private func split(_ text: String, emotes: [String: EmoteInfo]) -> [ChatFragment] {
        let parts = text.split(separator: " ", omittingEmptySubsequences: false)
        var fragments: [ChatFragment] = []
        for (index, part) in parts.enumerated() {
            let word = String(part)
            if let emote = emotes[word] {
                fragments.append(.thirdParty(code: emote.code, url: emote.url, zeroWidth: emote.zeroWidth))
            } else if !word.isEmpty {
                fragments.append(.text(word))
            }
            if index < parts.count - 1 {
                fragments.append(.text(" "))
            }
        }
        return fragments
    }

    private func loadSafe(_ work: () async throws -> [EmoteInfo]) async -> [EmoteInfo] {
        (try? await work()) ?? []
    }

    private func cached(_ key: String) -> [EmoteInfo]? {
        guard let hit = cache[key], hit.expires > Date() else { return nil }
        return hit.emotes
    }

    private func remember(_ key: String, _ emotes: [EmoteInfo]) -> [EmoteInfo] {
        cache[key] = (Date().addingTimeInterval(600), emotes)
        return emotes
    }

    private func json(_ url: String) async throws -> Any? {
        guard let parsed = URL(string: url) else { return nil }
        let (data, response) = try await session.data(from: parsed)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 404 { return nil }
        guard (200..<300).contains(status) else { throw FroschError.network("Emote-Quelle \(status)") }
        return try JSONSerialization.jsonObject(with: data)
    }

    private func loadSevenGlobal() async throws -> [EmoteInfo] {
        if let hit = cached("7tv-global") { return hit }
        let data = try await json("https://7tv.io/v3/emote-sets/global") as? [String: Any]
        let emotes = ((data?["emotes"] as? [[String: Any]]) ?? []).compactMap(sevenEmote)
        return remember("7tv-global", emotes)
    }

    private func loadSevenChannel(_ userID: String) async throws -> [EmoteInfo] {
        let key = "7tv-\(userID)"
        if let hit = cached(key) { return hit }
        let data = try await json("https://7tv.io/v3/users/twitch/\(userID)") as? [String: Any]
        let set = data?["emote_set"] as? [String: Any]
        let emotes = ((set?["emotes"] as? [[String: Any]]) ?? []).compactMap(sevenEmote)
        return remember(key, emotes)
    }

    private func sevenEmote(_ raw: [String: Any]) -> EmoteInfo? {
        guard let code = raw["name"] as? String else { return nil }
        let data = raw["data"] as? [String: Any]
        let host = data?["host"] as? [String: Any]
        guard var url = host?["url"] as? String else { return nil }
        if url.hasPrefix("//") { url = "https:" + url }
        let files = host?["files"] as? [[String: Any]] ?? []
        let file = files.contains(where: { ($0["name"] as? String) == "2x.webp" }) ? "2x.webp" : ((files.first?["name"] as? String) ?? "2x.webp")
        let flags = raw["flags"] as? Int ?? 0
        let dataFlags = data?["flags"] as? Int ?? 0
        return EmoteInfo(code: code, url: "\(url)/\(file)", zeroWidth: (flags & 1) != 0 || (dataFlags & 256) != 0, provider: "7tv")
    }

    private func loadBttvGlobal() async throws -> [EmoteInfo] {
        if let hit = cached("bttv-global") { return hit }
        let data = try await json("https://api.betterttv.net/3/cached/emotes/global") as? [[String: Any]] ?? []
        return remember("bttv-global", data.compactMap(bttvEmote))
    }

    private func loadBttvChannel(_ userID: String) async throws -> [EmoteInfo] {
        let key = "bttv-\(userID)"
        if let hit = cached(key) { return hit }
        let data = try await json("https://api.betterttv.net/3/cached/users/twitch/\(userID)") as? [String: Any]
        let list = ((data?["channelEmotes"] as? [[String: Any]]) ?? []) + ((data?["sharedEmotes"] as? [[String: Any]]) ?? [])
        return remember(key, list.compactMap(bttvEmote))
    }

    private func bttvEmote(_ raw: [String: Any]) -> EmoteInfo? {
        guard let id = raw["id"] as? String, let code = raw["code"] as? String else { return nil }
        return EmoteInfo(
            code: code,
            url: "https://cdn.betterttv.net/emote/\(id)/2x",
            zeroWidth: raw["modifier"] as? Bool ?? false,
            provider: "bttv"
        )
    }

    private func loadFfzGlobal() async throws -> [EmoteInfo] {
        if let hit = cached("ffz-global") { return hit }
        let data = try await json("https://api.frankerfacez.com/v1/set/global") as? [String: Any]
        var emotes: [EmoteInfo] = []
        let sets = data?["sets"] as? [String: Any] ?? [:]
        for setID in data?["default_sets"] as? [Int] ?? [] {
            let set = sets[String(setID)] as? [String: Any]
            for item in set?["emoticons"] as? [[String: Any]] ?? [] {
                if let emote = ffzEmote(item) { emotes.append(emote) }
            }
        }
        return remember("ffz-global", emotes)
    }

    private func loadFfzChannel(_ login: String) async throws -> [EmoteInfo] {
        let key = "ffz-\(login)"
        if let hit = cached(key) { return hit }
        let data = try await json("https://api.frankerfacez.com/v1/room/\(login)") as? [String: Any]
        let room = data?["room"] as? [String: Any]
        let sets = data?["sets"] as? [String: Any] ?? [:]
        let setID = room?["set"] as? Int
        let set = setID.flatMap { sets[String($0)] as? [String: Any] }
        let emotes = ((set?["emoticons"] as? [[String: Any]]) ?? []).compactMap(ffzEmote)
        return remember(key, emotes)
    }

    private func ffzEmote(_ raw: [String: Any]) -> EmoteInfo? {
        guard let name = raw["name"] as? String else { return nil }
        let animated = raw["animated"] as? [String: String]
        let urls = animated ?? (raw["urls"] as? [String: String]) ?? [:]
        guard var url = urls["2"] ?? urls["4"] ?? urls["1"] else { return nil }
        if url.hasPrefix("//") { url = "https:" + url }
        return EmoteInfo(code: name, url: url, zeroWidth: raw["modifier"] as? Bool ?? false, provider: "ffz")
    }
}
