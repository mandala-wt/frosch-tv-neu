import Foundation

public enum Formatters {
    public static func viewers(_ value: Int) -> String {
        if value >= 1_000_000 {
            return String(format: "%.1f Mio.", Double(value) / 1_000_000).replacingOccurrences(of: ".", with: ",")
        }
        if value >= 1000 {
            return String(format: "%.1f Tsd.", Double(value) / 1000).replacingOccurrences(of: ".", with: ",")
        }
        return "\(value)"
    }

    public static func duration(_ seconds: Int) -> String {
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        let rest = seconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, rest)
        }
        return String(format: "%d:%02d", minutes, rest)
    }

    public static func clock(_ seconds: Double) -> String {
        duration(Int(max(0, seconds)))
    }
}
