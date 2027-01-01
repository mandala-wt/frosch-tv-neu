import Foundation

public actor VODReplayController {
    public typealias Loader = @Sendable (_ offset: Int?, _ cursor: String?) async throws -> VodChatPage

    private let loader: Loader
    private var cache: [ChatMessage] = []
    private var seen = Set<String>()
    private var cursor: String?
    private var hasNext = true
    private var lastTime: Double = 0
    private var delay: Double = 0
    private var started = false

    public init(loader: @escaping Loader) {
        self.loader = loader
    }

    public func reset() {
        cache = []
        seen = []
        cursor = nil
        hasNext = true
        lastTime = 0
        delay = 0
        started = false
    }

    public func visibleMessages(at currentTime: Double, delay: Double) async throws -> (messages: [ChatMessage], status: String) {
        let time = max(0, currentTime)
        let jumped = started && abs(time - lastTime) > 2.25
        lastTime = time
        self.delay = max(0, delay)
        started = true
        let target = max(0, lastTime - self.delay)
        if cache.isEmpty || jumped || !covers(target) {
            try await seek(target)
        } else {
            try await ensureBuffer(target)
        }
        let visible = cache.filter { ($0.offset ?? 0) <= target }.suffix(220)
        let status = cache.isEmpty ? "Kein Chat für diese Aufzeichnung" : "Chat-Replay"
        return (Array(visible), status)
    }

    private func covers(_ target: Double) -> Bool {
        guard let first = cache.first?.offset, let last = cache.last?.offset else { return false }
        if target + 1 < first - 2 && first > 1 { return false }
        if target > last + 1 && hasNext { return false }
        return true
    }

    private func seek(_ target: Double) async throws {
        cache = []
        seen = []
        cursor = nil
        hasNext = true
        let start = target < 30 ? 0 : Int(target)
        let page = try await loader(start, nil)
        ingest(page)
        try await ensureBuffer(target)
    }

    private func ensureBuffer(_ target: Double) async throws {
        var pages = 0
        while hasNext && pages < 6 {
            let last = cache.last?.offset ?? -1
            let ahead = cache.filter { ($0.offset ?? 0) > target }.count
            if !cache.isEmpty && last >= target + 180 && ahead >= 40 { return }
            pages += 1
            let page: VodChatPage
            if let cursor {
                page = try await loader(nil, cursor)
            } else {
                page = try await loader(Int(target), nil)
            }
            ingest(page)
        }
    }

    private func ingest(_ page: VodChatPage) {
        for message in page.messages where !seen.contains(message.id) {
            seen.insert(message.id)
            cache.append(message)
        }
        cache.sort { ($0.offset ?? 0) < ($1.offset ?? 0) }
        cursor = page.cursor
        hasNext = page.hasNextPage
        if cache.count > 4000 {
            let keepFrom = max(0, max(0, lastTime - delay) - 90)
            let kept = cache.filter { ($0.offset ?? 0) >= keepFrom }
            cache = kept.isEmpty ? Array(cache.suffix(1500)) : kept
            seen = Set(cache.map(\.id))
        }
    }
}
