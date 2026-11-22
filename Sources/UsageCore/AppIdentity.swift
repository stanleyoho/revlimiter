/// Single source of truth for the app's public name, so the User-Agent header
/// and the Application Support folder cannot drift apart from the bundle name.
public enum AppIdentity {
    public static let name = "Revlimiter"
    public static let userAgent = "\(name)/0.1"
}
