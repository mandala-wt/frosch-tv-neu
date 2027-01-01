import Foundation

public enum DiagnosticRedactor {
    private static let patterns: [NSRegularExpression] = {
        let raw = [
            #"(?i)bearer\s+[A-Za-z0-9._\-+/=]+"#,
            #"(?i)authorization\s*[:=]\s*\S+(?:\s+\S+)?"#,
            #"(?i)(access_token|refresh_token|client_secret|client_id|password|passwd|token|sig|signature)\s*[=:]\s*[^\s&]+"#,
            #"(?i)(x-froschtv-archiver-token|x-cursor-app-token)\s*[:=]\s*\S+"#,
            #"oauth:[A-Za-z0-9]+"#,
            #"(?i)cookie\s*[:=]\s*\S+"#,
        ]
        return raw.compactMap { try? NSRegularExpression(pattern: $0) }
    }()

    public static func redact(_ text: String) -> String {
        var output = text
        for regex in patterns {
            let range = NSRange(output.startIndex..<output.endIndex, in: output)
            output = regex.stringByReplacingMatches(in: output, range: range, withTemplate: "[entfernt]")
        }
        output = output.replacingOccurrences(
            of: #"(?i)(https?://)([^/\s]+)"#,
            with: "$1[host]",
            options: .regularExpression
        )
        if output.count > 400 {
            let index = output.index(output.startIndex, offsetBy: 400)
            output = String(output[..<index]) + "…"
        }
        return output
    }

    public static func containsSensitiveMaterial(_ text: String) -> Bool {
        let lowered = text.lowercased()
        let needles = ["bearer ", "access_token", "refresh_token", "client_secret", "oauth:", "authorization:"]
        return needles.contains { lowered.contains($0) }
    }
}
