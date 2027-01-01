import Foundation

public final class LiveChatClient: @unchecked Sendable {
    public var onMessage: ((ChatMessage) -> Void)?
    public var onStatus: ((String) -> Void)?

    private let login: String
    private let session: URLSession
    private var task: URLSessionWebSocketTask?
    private var closed = false
    private var retry = 0
    private var receiveLoop: Task<Void, Never>?

    public init(login: String, session: URLSession = .shared) {
        self.login = login.lowercased()
        self.session = session
    }

    public func connect() {
        closed = false
        open()
    }

    public func disconnect() {
        closed = true
        receiveLoop?.cancel()
        receiveLoop = nil
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
        DiagnosticRingBuffer.shared.record(category: "chat", message: "Live-Chat getrennt")
    }

    private func open() {
        guard !closed else { return }
        onStatus?(retry == 0 ? "Chat wird verbunden…" : "Chat wird neu verbunden…")
        let socket = session.webSocketTask(with: URL(string: "wss://irc-ws.chat.twitch.tv:443")!)
        task = socket
        socket.resume()
        let nick = "justinfan\(Int.random(in: 10000...89999))"
        send("CAP REQ :twitch.tv/tags twitch.tv/commands")
        send("PASS SCHMOOPIIE")
        send("NICK \(nick)")
        send("JOIN #\(login)")
        DiagnosticRingBuffer.shared.record(category: "chat", message: "Live-Chat verbindet")
        receiveLoop = Task { [weak self] in
            await self?.listen(socket)
        }
    }

    private func listen(_ socket: URLSessionWebSocketTask) async {
        while !closed, task === socket {
            do {
                let message = try await socket.receive()
                let text: String
                switch message {
                case .string(let value): text = value
                case .data(let data): text = String(decoding: data, as: UTF8.self)
                @unknown default: continue
                }
                handle(text, socket: socket)
            } catch {
                if !closed { reconnect() }
                return
            }
        }
    }

    private func handle(_ payload: String, socket: URLSessionWebSocketTask) {
        for line in payload.split(separator: "\r\n", omittingEmptySubsequences: true) {
            let raw = String(line)
            let command = IRCParser.command(of: raw)
            if command == "PING" {
                let rest = raw.split(separator: " ", maxSplits: 1).dropFirst().first.map(String.init) ?? ""
                send("PONG \(rest)")
            } else if command == "RECONNECT" {
                reconnect(immediate: true)
                return
            } else if command == "001" {
                retry = 0
                onStatus?("Live-Chat")
            } else if command == "PRIVMSG", let message = IRCParser.parsePrivmsg(raw) {
                onMessage?(message)
            }
        }
        _ = socket
    }

    private func send(_ text: String) {
        task?.send(.string(text)) { [weak self] error in
            if error != nil { self?.reconnect() }
        }
    }

    private func reconnect(immediate: Bool = false) {
        guard !closed else { return }
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
        retry += 1
        onStatus?("Chat getrennt")
        DiagnosticRingBuffer.shared.record(category: "chat", message: "Live-Chat neu verbinden")
        let delay = immediate ? 0.0 : min(8.0, 0.6 * Double(retry))
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            self?.open()
        }
    }
}
