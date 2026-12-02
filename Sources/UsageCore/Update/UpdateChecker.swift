import Foundation

public struct UpdateRelease: Equatable, Sendable {
    public let version: String
    public let url: URL
}

/// Owns the persisted check state. Callers use the returned release to post a notification.
@MainActor
public final class UpdateChecker {
    public static let requestHost = "api.github.com"
    public static let enabledKey = "checkForUpdates"
    private static let repository = "stanleyoho/revlimiter"
    private static let endpoint = URL(string: "https://\(requestHost)/repos/\(repository)/releases/latest")!
    private static let releasePrefix = "https://github.com/\(repository)/releases/"
    private static let interval: TimeInterval = 24 * 60 * 60

    private static let lastCheckKey = "updateLastCheck"
    private static let latestVersionKey = "updateLatestVersion"
    private static let latestURLKey = "updateLatestURL"
    private static let dismissedVersionKey = "updateDismissedVersion"
    private static let notifiedVersionKey = "updateNotifiedVersion"

    private let installedVersion: ReleaseVersion?
    private let defaults: UserDefaults
    private let client: any HTTPClient
    private var isChecking = false

    public init(runningVersion: String?, defaults: UserDefaults = .standard, client: any HTTPClient = URLSessionHTTPClient()) {
        installedVersion = ReleaseVersion(runningVersion).flatMap { $0.description == "0.0.0" ? nil : $0 }
        self.defaults = defaults
        self.client = client
    }

    public var runningVersion: String? { installedVersion?.description }

    public static func isEnabled(in defaults: UserDefaults) -> Bool {
        defaults.object(forKey: enabledKey) as? Bool ?? true
    }

    public var visibleRelease: UpdateRelease? {
        guard Self.isEnabled(in: defaults), let installedVersion,
              let version = storedVersion(forKey: Self.latestVersionKey), version > installedVersion,
              isNewer(version, thanStoredVersionForKey: Self.dismissedVersionKey),
              let url = Self.validatedReleaseURL(defaults.string(forKey: Self.latestURLKey)) else { return nil }
        return UpdateRelease(version: version.description, url: url)
    }

    public func dismissVisibleRelease() {
        guard let release = visibleRelease else { return }
        defaults.set(release.version, forKey: Self.dismissedVersionKey)
    }

    public func checkIfDue(now: Date = Date()) async -> UpdateRelease? {
        guard let installedVersion, Self.isEnabled(in: defaults), !isChecking else { return nil }
        if let lastCheck = defaults.object(forKey: Self.lastCheckKey) as? Date,
           lastCheck <= now, now.timeIntervalSince(lastCheck) < Self.interval { return nil }

        isChecking = true
        defer { isChecking = false }
        defaults.set(now, forKey: Self.lastCheckKey)

        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "GET"
        request.httpShouldHandleCookies = false
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue(AppIdentity.userAgent, forHTTPHeaderField: "User-Agent")

        guard let (data, response) = try? await client.send(request), response.statusCode == 200,
              Self.isEnabled(in: defaults),
              let payload = try? JSONDecoder().decode(ReleaseResponse.self, from: data),
              payload.draft != true, payload.prerelease != true,
              let version = ReleaseVersion(payload.tag, allowsTagPrefix: true),
              let url = Self.validatedReleaseURL(payload.url) else { return nil }

        guard version > installedVersion else {
            defaults.removeObject(forKey: Self.latestVersionKey)
            defaults.removeObject(forKey: Self.latestURLKey)
            return nil
        }

        defaults.set(version.description, forKey: Self.latestVersionKey)
        defaults.set(url.absoluteString, forKey: Self.latestURLKey)
        guard isNewer(version, thanStoredVersionForKey: Self.notifiedVersionKey) else { return nil }
        return UpdateRelease(version: version.description, url: url)
    }

    public func markNotified(_ version: String) {
        guard let version = ReleaseVersion(version),
              isNewer(version, thanStoredVersionForKey: Self.notifiedVersionKey) else { return }
        defaults.set(version.description, forKey: Self.notifiedVersionKey)
    }

    public static func validatedReleaseURL(_ value: String?) -> URL? {
        guard let value, value.hasPrefix(releasePrefix),
              let url = URL(string: value, encodingInvalidCharacters: false),
              let path = URLComponents(url: url, resolvingAgainstBaseURL: false)?.path,
              !path.contains("\\"),
              !path.split(separator: "/").contains(where: { $0 == "." || $0 == ".." }) else { return nil }
        return url
    }

    private func storedVersion(forKey key: String) -> ReleaseVersion? {
        ReleaseVersion(defaults.string(forKey: key))
    }

    private func isNewer(_ version: ReleaseVersion, thanStoredVersionForKey key: String) -> Bool {
        guard let stored = storedVersion(forKey: key) else { return true }
        return version > stored
    }
}

private struct ReleaseResponse: Decodable {
    let tag: String
    let url: String
    let draft: Bool?
    let prerelease: Bool?

    enum CodingKeys: String, CodingKey {
        case tag = "tag_name"
        case url = "html_url"
        case draft, prerelease
    }
}

private struct ReleaseVersion: Comparable, CustomStringConvertible {
    // Canonical decimal components let us compare versions without integer overflow.
    private let components: [String]

    init?(_ value: String?, allowsTagPrefix: Bool = false) {
        guard let value else { return nil }
        let tag = allowsTagPrefix && value.hasPrefix("v") ? value.dropFirst() : value[...]
        let parts = tag.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3, parts.allSatisfy({ part in
            !part.isEmpty && part.utf8.allSatisfy { (48...57).contains($0) }
        }) else { return nil }
        components = parts.map { part in
            let significant = part.drop(while: { $0 == "0" })
            return significant.isEmpty ? "0" : String(significant)
        }
    }

    var description: String { components.joined(separator: ".") }

    static func < (lhs: Self, rhs: Self) -> Bool {
        for (left, right) in zip(lhs.components, rhs.components) where left != right {
            return left.count == right.count ? left < right : left.count < right.count
        }
        return false
    }
}
