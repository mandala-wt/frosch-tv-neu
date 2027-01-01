import Foundation

public struct BugReportPayload: Codable, Equatable, Sendable {
    public var format: String
    public var formatVersion: Int
    public var createdAt: Date
    public var appVersion: String
    public var build: String
    public var platform: String
    public var osVersion: String
    public var description: String
    public var screenshotAttached: Bool
    public var events: [DiagnosticEvent]

    public init(
        format: String = FroschKit.diagnosticFormat,
        formatVersion: Int = FroschKit.diagnosticFormatVersion,
        createdAt: Date = Date(),
        appVersion: String,
        build: String,
        platform: String,
        osVersion: String,
        description: String,
        screenshotAttached: Bool,
        events: [DiagnosticEvent]
    ) {
        self.format = format
        self.formatVersion = formatVersion
        self.createdAt = createdAt
        self.appVersion = appVersion
        self.build = build
        self.platform = platform
        self.osVersion = osVersion
        self.description = DiagnosticRedactor.redact(description)
        self.screenshotAttached = screenshotAttached
        self.events = events
    }
}

public enum BugReportBuilder {
    public static func make(
        description: String,
        screenshotAttached: Bool,
        appVersion: String,
        build: String,
        platform: String,
        osVersion: String,
        buffer: DiagnosticRingBuffer = .shared,
        createdAt: Date = Date()
    ) -> BugReportPayload {
        BugReportPayload(
            createdAt: createdAt,
            appVersion: appVersion,
            build: build,
            platform: platform,
            osVersion: osVersion,
            description: description,
            screenshotAttached: screenshotAttached,
            events: buffer.snapshot()
        )
    }

    public static func jsonData(_ payload: BugReportPayload) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(payload)
    }

    public static func jsonString(_ payload: BugReportPayload) throws -> String {
        String(decoding: try jsonData(payload), as: UTF8.self)
    }
}
