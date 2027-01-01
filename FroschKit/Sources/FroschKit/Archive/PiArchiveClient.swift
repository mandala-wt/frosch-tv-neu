import Foundation

/// Spricht dieselbe HTTP-Schnittstelle wie die bisherige FroschTV-Web-App.
/// Der Raspberry Pi selbst wird nicht direkt angesprochen und muss nicht geändert werden.
public actor PiArchiveClient {
    private var config: AppConfig
    private let session: URLSession

    public init(config: AppConfig, session: URLSession = .shared) {
        self.config = config
        self.session = session
    }

    public func updateConfig(_ config: AppConfig) {
        self.config = config
    }

    public func list() async throws -> (jobs: [ArchiveJob], pi: PiStatus) {
        let payload: ArchiveListPayload = try await getJSON("/api/archive")
        let pi = PiStatus(
            online: payload.online ?? false,
            diskFreeBytes: payload.pi?.diskFreeBytes,
            diskTotalBytes: payload.pi?.diskTotalBytes,
            download: payload.pi?.download
        )
        return (payload.jobs ?? [], pi)
    }

    public func save(videoID: String) async throws -> ArchiveJob {
        let payload: ArchiveJobPayload = try await sendJSON("/api/archive", method: "POST", body: ["videoId": videoID])
        guard let job = payload.job else { throw FroschError.archive("Archivauftrag fehlt") }
        DiagnosticRingBuffer.shared.record(category: "archiv", message: "Aufzeichnung zum Speichern vorgemerkt")
        return job
    }

    public func job(id: String) async throws -> ArchiveJob {
        let payload: ArchiveJobPayload = try await getJSON("/api/archive/\(id)")
        guard let job = payload.job else { throw FroschError.archive("Archiv nicht gefunden") }
        return job
    }

    public func delete(id: String) async throws {
        _ = try await sendJSON("/api/archive/\(id)", method: "DELETE", body: nil) as ArchiveOK
        DiagnosticRingBuffer.shared.record(category: "archiv", message: "Archivauftrag gelöscht")
    }

    public func chapters(id: String) async throws -> [ArchiveChapter] {
        let payload: ChapterPayload = try await getJSON("/api/archive/\(id)/chapters")
        return payload.chapters ?? []
    }

    public func chat(id: String, offset: Int?, cursor: String?) async throws -> VodChatPage {
        var path = "/api/archive/\(id)/chat?"
        if let cursor {
            path += "cursor=\(cursor.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? cursor)"
        } else {
            path += "offset=\(offset ?? 0)"
        }
        return try await getJSON(path)
    }

    public func emotes(id: String) async throws -> [String: EmoteInfo] {
        try await getJSON("/api/archive/\(id)/emotes")
    }

    public func search(_ query: String) async throws -> [ArchiveSearchHit] {
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        let payload: SearchPayload = try await getJSON("/api/archive/search?q=\(encoded)")
        return payload.hits ?? []
    }

    public func videoURL(jobID: String) throws -> URL {
        try makeURL("/api/archive/\(jobID)/video")
    }

    public func videoRequest(jobID: String, start: Int, end: Int) throws -> URLRequest {
        var request = URLRequest(url: try videoURL(jobID: jobID))
        applyHeaders(&request)
        request.setValue("bytes=\(start)-\(end)", forHTTPHeaderField: "Range")
        return request
    }

    public func authorizedRequest(for url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        applyHeaders(&request)
        return request
    }

    private func getJSON<T: Decodable>(_ path: String) async throws -> T {
        var request = URLRequest(url: try makeURL(path))
        applyHeaders(&request)
        let (data, response) = try await session.data(for: request)
        try throwIfNeeded(response, data: data)
        return try JSONDecoder().decode(T.self, from: data)
    }

    private func sendJSON<T: Decodable>(_ path: String, method: String, body: [String: String]?) async throws -> T {
        var request = URLRequest(url: try makeURL(path))
        request.httpMethod = method
        applyHeaders(&request)
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(body)
        }
        let (data, response) = try await session.data(for: request)
        try throwIfNeeded(response, data: data)
        if data.isEmpty, T.self == ArchiveOK.self {
            return ArchiveOK(ok: true) as! T
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    private func makeURL(_ path: String) throws -> URL {
        guard config.hasArchive, let url = URL(string: config.archiveBaseURL + path) else {
            throw FroschError.missingConfiguration("Archiv-Server-URL fehlt. Bitte in den Einstellungen eintragen.")
        }
        return url
    }

    private func applyHeaders(_ request: inout URLRequest) {
        request.setValue("no-store", forHTTPHeaderField: "Cache-Control")
        if !config.archiveAccessToken.isEmpty {
            request.setValue("Bearer \(config.archiveAccessToken)", forHTTPHeaderField: "Authorization")
        }
        if !config.archiveGateHeaderName.isEmpty, !config.archiveGateHeaderValue.isEmpty {
            request.setValue(config.archiveGateHeaderValue, forHTTPHeaderField: config.archiveGateHeaderName)
        }
    }

    private func throwIfNeeded(_ response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else { return }
        guard (200..<300).contains(http.statusCode) else {
            let payload = try? JSONDecoder().decode(ErrorPayload.self, from: data)
            throw FroschError.archive(payload?.error ?? "Archiv antwortete mit \(http.statusCode)")
        }
    }

    private struct ArchiveListPayload: Decodable {
        var jobs: [ArchiveJob]?
        var online: Bool?
        var pi: PiPayload?
    }

    private struct PiPayload: Decodable {
        var diskFreeBytes: Int64?
        var diskTotalBytes: Int64?
        var download: String?
    }

    private struct ArchiveJobPayload: Decodable {
        var job: ArchiveJob?
    }

    private struct ArchiveOK: Decodable {
        var ok: Bool?
    }

    private struct ChapterPayload: Decodable {
        var chapters: [ArchiveChapter]?
    }

    private struct SearchPayload: Decodable {
        var hits: [ArchiveSearchHit]?
    }

    private struct ErrorPayload: Decodable {
        var error: String?
    }
}

extension VodChatPage: Decodable {
    enum CodingKeys: String, CodingKey {
        case messages, cursor, hasNextPage
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        messages = try container.decodeIfPresent([ChatMessage].self, forKey: .messages) ?? []
        cursor = try container.decodeIfPresent(String.self, forKey: .cursor)
        hasNextPage = try container.decodeIfPresent(Bool.self, forKey: .hasNextPage) ?? false
    }
}
