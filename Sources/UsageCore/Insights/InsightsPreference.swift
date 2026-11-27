import Foundation

/// The opt-in switch. Defaults to off: until the user turns it on, no log folder is touched.
public enum InsightsPreference {
    public static let key = "insightsEnabled"

    public static func isEnabled(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: key) as? Bool ?? false
    }

    public static func set(_ enabled: Bool, in defaults: UserDefaults = .standard) {
        defaults.set(enabled, forKey: key)
    }
}
