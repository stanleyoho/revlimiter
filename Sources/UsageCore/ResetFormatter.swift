import Foundation

public enum ResetFormatter {
    public static func short(from now: Date, to reset: Date?) -> String {
        guard let reset else { return "—" }
        let seconds = reset.timeIntervalSince(now)
        if seconds < 0 { return String(localized: "Reset") }
        let minutes = Int(seconds) / 60
        if minutes < 1 { return "<1m" }
        let days = minutes / 1440
        let hours = (minutes % 1440) / 60
        let mins = minutes % 60
        if days > 0 { return "\(days)d \(hours)h" }
        if hours > 0 { return "\(hours)h \(mins)m" }
        return "\(mins)m"
    }
}
