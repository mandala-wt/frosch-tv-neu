import Foundation

public struct DiagnosticEvent: Codable, Equatable, Sendable {
    public var timestamp: Date
    public var category: String
    public var message: String

    public init(timestamp: Date, category: String, message: String) {
        self.timestamp = timestamp
        self.category = category
        self.message = message
    }
}

/// Begrenzter Ringpuffer der letzten Benutzeraktionen und Fehler.
/// Nimmt keine Streaminhalte, Chatnachrichten oder Zugangsdaten auf.
public final class DiagnosticRingBuffer: @unchecked Sendable {
    public static let shared = DiagnosticRingBuffer(capacity: 200)

    private let lock = NSLock()
    private var events: [DiagnosticEvent] = []
    public let capacity: Int
    private let clock: () -> Date

    public init(capacity: Int = 200, clock: @escaping () -> Date = Date.init) {
        self.capacity = max(1, capacity)
        self.clock = clock
    }

    public func record(category: String, message: String, at date: Date? = nil) {
        let event = DiagnosticEvent(
            timestamp: date ?? clock(),
            category: DiagnosticRedactor.redact(category),
            message: DiagnosticRedactor.redact(message)
        )
        lock.lock()
        events.append(event)
        if events.count > capacity {
            events.removeFirst(events.count - capacity)
        }
        lock.unlock()
    }

    public func snapshot() -> [DiagnosticEvent] {
        lock.lock()
        defer { lock.unlock() }
        return events
    }

    public func clear() {
        lock.lock()
        events.removeAll()
        lock.unlock()
    }

    public var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return events.count
    }
}
