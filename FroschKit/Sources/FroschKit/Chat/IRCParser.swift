import Foundation

public enum IRCParser {
    public static func parseTags(_ raw: String) -> [String: String] {
        var tags: [String: String] = [:]
        for part in raw.split(separator: ";", omittingEmptySubsequences: false) {
            if let index = part.firstIndex(of: "=") {
                let key = String(part[..<index])
                let value = String(part[part.index(after: index)...])
                tags[key] = value
            } else {
                tags[String(part)] = ""
            }
        }
        return tags
    }

    public static func unescapeTag(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\s", with: " ")
            .replacingOccurrences(of: "\\:", with: ";")
            .replacingOccurrences(of: "\\\\", with: "\\")
            .replacingOccurrences(of: "\\r", with: "")
            .replacingOccurrences(of: "\\n", with: "")
    }

    public static func twitchFragments(text: String, emotesTag: String) -> [ChatFragment] {
        if emotesTag.isEmpty {
            return text.isEmpty ? [] : [.text(text)]
        }
        var ranges: [(id: String, start: Int, end: Int)] = []
        for group in emotesTag.split(separator: "/") {
            let parts = group.split(separator: ":", maxSplits: 1)
            guard parts.count == 2 else { continue }
            let id = String(parts[0])
            guard id.range(of: #"^\d{1,12}$"#, options: .regularExpression) != nil else { continue }
            for position in parts[1].split(separator: ",") {
                let bounds = position.split(separator: "-")
                guard bounds.count == 2, let start = Int(bounds[0]), let end = Int(bounds[1]), end >= start else { continue }
                ranges.append((id, start, end))
            }
        }
        ranges.sort { $0.start < $1.start }
        let chars = Array(text)
        var fragments: [ChatFragment] = []
        var cursor = 0
        for range in ranges {
            if range.start < cursor { continue }
            if range.start > cursor {
                fragments.append(.text(String(chars[cursor..<min(range.start, chars.count)])))
            }
            let end = min(range.end + 1, chars.count)
            if range.start < chars.count {
                fragments.append(.twitchEmote(code: String(chars[range.start..<end]), id: range.id))
            }
            cursor = end
        }
        if cursor < chars.count {
            fragments.append(.text(String(chars[cursor...])))
        }
        return fragments
    }

    public static func parsePrivmsg(_ line: String) -> ChatMessage? {
        var rest = line
        var tags: [String: String] = [:]
        if rest.hasPrefix("@") {
            guard let space = rest.firstIndex(of: " ") else { return nil }
            tags = parseTags(String(rest[rest.index(after: rest.startIndex)..<space]))
            rest = String(rest[rest.index(after: space)...])
        }
        guard let match = rest.range(of: #"^:([^!]+)![^ ]+ PRIVMSG #[^ ]+ :(.*)$"#, options: .regularExpression) else {
            return nil
        }
        let matched = String(rest[match])
        guard let bang = matched.firstIndex(of: "!") else { return nil }
        let login = String(matched[matched.index(after: matched.startIndex)..<bang])
        guard let colon = matched.range(of: " :") else { return nil }
        let text = String(matched[colon.upperBound...])
        let display = unescapeTag(tags["display-name"] ?? "")
        let badges = (tags["badges"] ?? "")
            .split(separator: ",")
            .compactMap { badge -> ChatBadge? in
                let parts = badge.split(separator: "/")
                guard let set = parts.first, !set.isEmpty else { return nil }
                return ChatBadge(set: String(set), version: parts.count > 1 ? String(parts[1]) : "1")
            }
        return ChatMessage(
            id: tags["id"] ?? UUID().uuidString,
            offset: nil,
            login: login.isEmpty ? "unbekannt" : login,
            displayName: display.isEmpty ? login : display,
            color: (tags["color"]?.isEmpty == false ? tags["color"]! : "#d6dbe3"),
            badges: badges,
            fragments: twitchFragments(text: text, emotesTag: tags["emotes"] ?? "")
        )
    }

    public static func command(of line: String) -> String? {
        var rest = line
        if rest.hasPrefix("@"), let space = rest.firstIndex(of: " ") {
            rest = String(rest[rest.index(after: space)...])
        }
        if rest.hasPrefix(":"), let space = rest.firstIndex(of: " ") {
            rest = String(rest[rest.index(after: space)...])
        }
        return rest.split(separator: " ").first.map(String.init)
    }
}
