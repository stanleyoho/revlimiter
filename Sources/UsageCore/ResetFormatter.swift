import Foundation

public enum ResetFormatter {
    public static func short(from now: Date, to reset: Date?, locale: Locale = .current) -> String {
        guard let reset else { return "—" }
        let seconds = reset.timeIntervalSince(now)
        if seconds < 0 { return String(localized: "Reset") }

        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        let formatter = DateComponentsFormatter()
        formatter.calendar = calendar
        formatter.allowedUnits = [.day, .hour, .minute]
        formatter.unitsStyle = .abbreviated
        formatter.maximumUnitCount = 2
        // Round down before formatting so dropping a unit cannot round up the countdown.
        let precision: TimeInterval = seconds >= 86_400 ? 3_600 : 60
        let truncated = (seconds / precision).rounded(.down) * precision
        guard let duration = formatter.string(from: max(truncated, 60)) else { return "—" }
        return seconds < 60 ? String(localized: "<\(duration)") : duration
    }
}
