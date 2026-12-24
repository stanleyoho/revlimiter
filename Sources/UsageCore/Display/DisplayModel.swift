import Foundation

public struct MenuBarItem: Equatable, Sendable {
    public let provider: ProviderID
    public let text: String
    public let severity: Severity
    /// No successful update for more than 120 s: drawn dimmed.
    public let isStale: Bool

    public init(provider: ProviderID, text: String, severity: Severity, isStale: Bool = false) {
        self.isStale = isStale
        self.provider = provider
        self.text = text
        self.severity = severity
    }
}

public struct PillItem: Equatable, Sendable {
    public let provider: ProviderID
    public let text: String
    public let severity: Severity
    public let isStale: Bool

    public init(provider: ProviderID, text: String, severity: Severity, isStale: Bool = false) {
        self.provider = provider
        self.text = text
        self.severity = severity
        self.isStale = isStale
    }
}

public struct MergedLimit: Equatable, Sendable, Identifiable {
    public let limit: UsageLimit
    public let memberNames: [String]
    public var id: String { limit.id }
}

public enum DisplayModel {
    private struct LimitMergeKey: Hashable {
        let group: LimitGroup
        let roundedPercent: Double
        let resetsAt: Date?
        let windowSeconds: Int?

        init(_ limit: UsageLimit, percent: Double) {
            group = limit.group
            roundedPercent = percent.rounded()
            resetsAt = limit.resetsAt
            windowSeconds = limit.windowSeconds
        }
    }
    public static func statusMessage(for error: ProviderError, provider _: ProviderID,
                                     nextAttemptAt: Date?, now: Date) -> String {
        switch error {
        case .authExpired:
            String(localized: "Signed out: open codex once to fix")
        case .notSetUp:
            String(localized: "Not set up on this Mac")
        case .notRunning:
            String(localized: "Open Antigravity to read usage")
        case .formatChanged, .http(404), .http(410):
            String(localized: "Data format changed; update Revlimiter")
        case .rateLimited:
            rateLimitMessage(nextAttemptAt: nextAttemptAt, now: now)
        case .http, .network:
            String(localized: "Can't read right now; retrying soon")
        }
    }

    /// Rate-limit status line; minutes are rounded up, minimum 1.
    public static func rateLimitMessage(nextAttemptAt: Date?, now: Date) -> String {
        guard let nextAttemptAt else { return String(localized: "Can't read right now; retrying soon") }
        let minutes = max(1, Int((nextAttemptAt.timeIntervalSince(now) / 60).rounded(.up)))
        return String(localized: "Rate limited; retrying in about \(minutes) min")
    }

    /// Splits limits into general and model-scoped, keeping the original order in both.
    public static func splitByModel(_ limits: [UsageLimit]) -> (general: [UsageLimit], modelScoped: [UsageLimit]) {
        (limits.filter { $0.model == nil }, limits.filter { $0.model != nil })
    }

    /// Percent used, treating a limit whose reset time has passed as 0.
    public static func effectivePercent(_ limit: UsageLimit, now: Date) -> Double {
        if let resetsAt = limit.resetsAt, resetsAt <= now { return 0 }
        return limit.percentUsed
    }

    public static func elapsedFraction(_ limit: UsageLimit, now: Date) -> Double? {
        guard let seconds = limit.windowSeconds, seconds > 0,
              let resetsAt = limit.resetsAt, resetsAt > now else { return nil }
        return min(1, max(0, 1 - resetsAt.timeIntervalSince(now) / Double(seconds)))
    }

    public static func panelGeneralRows(_ limits: [UsageLimit], provider: ProviderID, now: Date) -> [MergedLimit] {
        switch provider {
        case .codex: limits.map { MergedLimit(limit: $0, memberNames: []) }
        case .antigravity: mergeIdentical(limits, now: now)
        }
    }

    public static func mergeIdentical(_ limits: [UsageLimit], now: Date) -> [MergedLimit] {
        var remaining = Dictionary(grouping: limits) { limit in
            LimitMergeKey(limit, percent: effectivePercent(limit, now: now))
        }
        return limits.compactMap { first in
            let percent = effectivePercent(first, now: now)
            let key = LimitMergeKey(first, percent: percent)
            guard let members = remaining.removeValue(forKey: key) else { return nil }
            guard members.count > 1 else { return MergedLimit(limit: first, memberNames: []) }

            var merged = first
            merged.percentUsed = members.map { effectivePercent($0, now: now) }.max() ?? percent
            let names = members.map { limit in
                let family = limit.id.prefix { $0 != "|" }
                let prefix = "Gemini "
                return String(family.hasPrefix(prefix) ? family.dropFirst(prefix.count) : family)
            }
            return MergedLimit(limit: merged, memberNames: names)
        }
    }

    public static func menuBarItems(_ states: [ProviderID: ProviderState], warn: Double,
                                    critical: Double, now: Date,
                                    hidden: Set<ProviderID> = []) -> [MenuBarItem] {
        ProviderID.allCases.compactMap { provider in
            guard !hidden.contains(provider),
                  let s = summary(provider, states, warn: warn, critical: critical, now: now) else { return nil }
            let text = s.shown.map { String(Int($0.rounded())) }.joined(separator: "/")
            return MenuBarItem(provider: provider, text: text, severity: s.severity, isStale: s.isStale)
        }
    }

    /// Same providers, severity and staleness as `menuBarItems`, but the text is the highest percent only.
    public static func pillItems(_ states: [ProviderID: ProviderState], warn: Double,
                                 critical: Double, now: Date,
                                 hidden: Set<ProviderID> = []) -> [PillItem] {
        ProviderID.allCases.compactMap { provider in
            guard !hidden.contains(provider),
                  let s = summary(provider, states, warn: warn, critical: critical, now: now) else { return nil }
            return PillItem(provider: provider, text: "\(Int(s.highest.rounded()))%",
                            severity: s.severity, isStale: s.isStale)
        }
    }

    /// The menu bar shows the RL glyph instead of usage when usage is off or every provider is hidden.
    public static func showsGlyph(showUsage: Bool, hidden: Set<ProviderID>) -> Bool {
        !showUsage || allHidden(hidden)
    }

    /// True when every provider is hidden.
    public static func allHidden(_ hidden: Set<ProviderID>) -> Bool {
        Set(ProviderID.allCases).isSubset(of: hidden)
    }

    private static func summary(_ provider: ProviderID, _ states: [ProviderID: ProviderState], warn: Double,
                                critical: Double, now: Date)
        -> (shown: [Double], highest: Double, severity: Severity, isStale: Bool)? {
        guard let snapshot = states[provider]?.snapshot else { return nil }
        let session = maxPercent(snapshot.limits, group: .session, now: now)
        let weekly = maxPercent(snapshot.limits, group: .weekly, now: now)
        let shown = [session, weekly].compactMap { $0 }
        guard let highest = shown.max() else { return nil }
        return (shown, highest, Severity.of(highest, warn: warn, critical: critical),
                states[provider]?.isStale(now: now) ?? true)
    }

    /// Limit with the highest effective percent; ties go to the earliest reset (nil last).
    /// The returned limit's `percentUsed` is replaced by its effective percent (0 once reset
    /// has passed), so callers can display `.percentUsed` directly.
    public static func mostCritical(_ snapshot: ProviderSnapshot, now: Date) -> UsageLimit? {
        let best = snapshot.limits.min { a, b in
            let pa = effectivePercent(a, now: now), pb = effectivePercent(b, now: now)
            if pa != pb { return pa > pb }
            switch (a.resetsAt, b.resetsAt) {
            case let (x?, y?): return x < y
            case (_?, nil): return true
            default: return false
            }
        }
        guard var limit = best else { return nil }
        limit.percentUsed = effectivePercent(limit, now: now)
        return limit
    }

    private static func maxPercent(_ limits: [UsageLimit], group: LimitGroup, now: Date) -> Double? {
        limits.filter { $0.group == group }.map { effectivePercent($0, now: now) }.max()
    }
}
