import Foundation

/// Single source of truth for the app's public name, so the User-Agent header
/// and the Application Support folder cannot drift apart from the bundle name.
public enum AppIdentity {
    public static let name = "Revlimiter"
    public static let userAgent = userAgent(infoDictionary: Bundle.main.infoDictionary)

    public static func userAgent(infoDictionary: [String: Any]?) -> String {
        let version = infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
        return "\(name)/\(version)"
    }
}
