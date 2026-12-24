import Foundation

public enum ProviderID: String, CaseIterable, Sendable, Codable {
    case claude, codex, antigravity

    public var displayName: String {
        displayName(bundle: .main, locale: .current)
    }

    public func displayName(bundle: Bundle, locale: Locale) -> String {
        switch self {
        case .claude: "Claude"
        case .codex: "Codex"
        case .antigravity: String(localized: "Gemini (Antigravity)", bundle: bundle, locale: locale)
        }
    }
}

public enum LimitGroup: String, Sendable, Codable { case session, weekly, other }

public struct UsageLimit: Equatable, Sendable, Codable {
    public var id: String
    public var label: String
    public var group: LimitGroup
    public var percentUsed: Double
    public var resetsAt: Date?
    public var windowSeconds: Int?
    /// Model name for the "Model-specific" section. Antigravity's per-model rows leave this nil.
    public var model: String?

    public init(id: String, label: String, group: LimitGroup, percentUsed: Double, resetsAt: Date?,
                model: String? = nil, windowSeconds: Int? = nil) {
        self.id = id
        self.label = label
        self.group = group
        self.percentUsed = percentUsed
        self.resetsAt = resetsAt
        self.windowSeconds = windowSeconds
        self.model = model
    }
}

public struct ProviderSnapshot: Equatable, Sendable, Codable {
    static func staleAfter(for provider: ProviderID) -> TimeInterval {
        provider == .claude ? 1800 : provider == .antigravity ? 660 : 120
    }

    public var provider: ProviderID
    public var planBadge: String?
    public var limits: [UsageLimit]
    /// When the usage was observed, which can precede the poll for log data.
    public var fetchedAt: Date
    public var note: String?

    public init(provider: ProviderID, planBadge: String?, limits: [UsageLimit], fetchedAt: Date, note: String?) {
        self.provider = provider
        self.planBadge = planBadge
        self.limits = limits
        self.fetchedAt = fetchedAt
        self.note = note
    }
}

public enum ProviderError: Error, Equatable, Sendable {
    case authExpired
    case formatChanged(String)
    case outdatedTool
    case notSetUp
    case rateLimited(retryAfter: TimeInterval?)
    case http(Int)
    case network(String)
}

public enum Severity: Int, Comparable, Sendable {
    case normal, warning, critical

    public static func < (lhs: Severity, rhs: Severity) -> Bool { lhs.rawValue < rhs.rawValue }

    public static func of(_ percent: Double, warn: Double, critical: Double) -> Severity {
        if percent >= critical { return .critical }
        if percent >= warn { return .warning }
        return .normal
    }
}

public struct ProviderState: Equatable, Sendable {
    public var snapshot: ProviderSnapshot?
    /// Data timestamp of the last successful snapshot.
    public var lastSuccess: Date?
    public var lastError: ProviderError?
    public var consecutiveFailures: Int
    /// True while the snapshot came from disk and no fetch has succeeded yet; always treated as stale.
    public var isRestored: Bool
    /// When the poller will next fetch; nil until scheduled.
    public var nextAttemptAt: Date?

    public init(snapshot: ProviderSnapshot? = nil, lastSuccess: Date? = nil,
                lastError: ProviderError? = nil, consecutiveFailures: Int = 0, isRestored: Bool = false,
                nextAttemptAt: Date? = nil) {
        self.snapshot = snapshot
        self.lastSuccess = lastSuccess
        self.lastError = lastError
        self.consecutiveFailures = consecutiveFailures
        self.isRestored = isRestored
        self.nextAttemptAt = nextAttemptAt
    }

    public mutating func apply(_ result: Result<ProviderSnapshot, ProviderError>, at _: Date) {
        switch result {
        case .success(let snap):
            snapshot = snap
            lastSuccess = snap.fetchedAt
            lastError = nil
            consecutiveFailures = 0
            isRestored = false
        case .failure(let error):
            lastError = error
            consecutiveFailures += 1
        }
    }

    public func isStale(now: Date) -> Bool {
        if isRestored { return true }
        guard let lastSuccess else { return true }
        return now.timeIntervalSince(lastSuccess) > ProviderSnapshot.staleAfter(for: snapshot?.provider ?? .codex)
    }
}

public protocol UsageProvider: Sendable {
    var id: ProviderID { get }
    func fetch(now: Date) async throws(ProviderError) -> ProviderSnapshot
}
