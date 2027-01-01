import XCTest
@testable import FroschKit

final class DiagnosticRingBufferTests: XCTestCase {
    func testCapacityKeepsNewestEventsInOrder() {
        var tick = Date(timeIntervalSince1970: 1_000)
        let buffer = DiagnosticRingBuffer(capacity: 3) {
            defer { tick = tick.addingTimeInterval(1) }
            return tick
        }
        buffer.record(category: "ui", message: "eins")
        buffer.record(category: "ui", message: "zwei")
        buffer.record(category: "ui", message: "drei")
        buffer.record(category: "ui", message: "vier")
        let snapshot = buffer.snapshot()
        XCTAssertEqual(snapshot.count, 3)
        XCTAssertEqual(snapshot.map(\.message), ["zwei", "drei", "vier"])
        XCTAssertEqual(snapshot.map(\.timestamp), [
            Date(timeIntervalSince1970: 1_001),
            Date(timeIntervalSince1970: 1_002),
            Date(timeIntervalSince1970: 1_003),
        ])
    }

    func testOrderingIsOldestToNewest() {
        let buffer = DiagnosticRingBuffer(capacity: 10)
        buffer.record(category: "a", message: "erste", at: Date(timeIntervalSince1970: 10))
        buffer.record(category: "b", message: "zweite", at: Date(timeIntervalSince1970: 20))
        let snapshot = buffer.snapshot()
        XCTAssertEqual(snapshot.first?.message, "erste")
        XCTAssertEqual(snapshot.last?.message, "zweite")
        XCTAssertLessThan(snapshot[0].timestamp, snapshot[1].timestamp)
    }

    func testRedactsCredentialsAndHosts() {
        let buffer = DiagnosticRingBuffer(capacity: 5)
        buffer.record(
            category: "auth",
            message: "Authorization: Bearer super-secret-token access_token=abcd refresh_token=efgh https://example.invalid/path"
        )
        let message = buffer.snapshot().first?.message ?? ""
        XCTAssertFalse(message.contains("super-secret-token"))
        XCTAssertFalse(message.contains("abcd"))
        XCTAssertFalse(message.contains("efgh"))
        XCTAssertFalse(message.contains("example.invalid"))
        XCTAssertTrue(message.contains("[entfernt]") || message.contains("[host]"))
        XCTAssertFalse(DiagnosticRedactor.containsSensitiveMaterial("Kanal geöffnet"))
    }

    func testBugReportOmitsSecretsAndKeepsUserText() throws {
        let buffer = DiagnosticRingBuffer(capacity: 5)
        buffer.record(category: "player", message: "Player hängt")
        let payload = BugReportBuilder.make(
            description: "Bild blieb stehen",
            screenshotAttached: false,
            appVersion: "1.0.0",
            build: "1",
            platform: "iOS",
            osVersion: "18.0",
            buffer: buffer,
            createdAt: Date(timeIntervalSince1970: 50)
        )
        XCTAssertEqual(payload.format, "froschtv-fehlerbericht")
        XCTAssertEqual(payload.events.count, 1)
        XCTAssertEqual(payload.description, "Bild blieb stehen")
        let json = try BugReportBuilder.jsonString(payload)
        XCTAssertTrue(json.contains("froschtv-fehlerbericht"))
        XCTAssertFalse(json.lowercased().contains("bearer "))
    }
}
