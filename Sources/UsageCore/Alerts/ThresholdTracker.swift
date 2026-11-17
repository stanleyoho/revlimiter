import Foundation

public struct ThresholdAlert: Equatable, Sendable {
    public let provider: ProviderID
    public let limitLabel: String
    public let threshold: Double
    public let percent: Double
    public let resetsAt: Date?

    public init(provider: ProviderID, limitLabel: String, threshold: Double,
                percent: Double, resetsAt: Date?) {
        self.provider = provider
        self.limitLabel = limitLabel
        self.threshold = threshold
        self.percent = percent
        self.resetsAt = resetsAt
    }
}

public struct ThresholdTracker: Codable, Equatable {
    public private(set) var fired: Set<String>

    public init() { fired = [] }

    /// Returns at most one alert per limit (the highest newly crossed threshold).
    /// Every crossed threshold is recorded so it cannot fire again in the same window.
    public mutating func alerts(for snapshot: ProviderSnapshot, thresholds: [Double],
                                now: Date) -> [ThresholdAlert] {
        let cutoff = now.timeIntervalSince1970 - 86400
        fired = fired.filter { key in
            // key = provider|limitID|epoch-or-none|threshold; limit IDs may contain "|".
            let parts = key.split(separator: "|", omittingEmptySubsequences: false)
            guard parts.count >= 4, let epoch = TimeInterval(parts[parts.count - 2]) else { return true }
            return epoch >= cutoff
        }

        let sorted = Set(thresholds).sorted()
        var result: [ThresholdAlert] = []
        for limit in snapshot.limits {
            // A window that ended over a day ago would be pruned and re-fire forever.
            if let reset = limit.resetsAt, reset.timeIntervalSince1970 < cutoff { continue }
            let epoch = limit.resetsAt.map { String(Int($0.timeIntervalSince1970)) } ?? "none"
            var highestNew: Double?
            for threshold in sorted where limit.percentUsed >= threshold {
                let key = "\(snapshot.provider.rawValue)|\(limit.id)|\(epoch)|\(Self.format(threshold))"
                if fired.insert(key).inserted { highestNew = threshold }
            }
            if let threshold = highestNew {
                result.append(ThresholdAlert(provider: snapshot.provider, limitLabel: limit.label,
                                             threshold: threshold, percent: limit.percentUsed,
                                             resetsAt: limit.resetsAt))
            }
        }
        return result
    }

    private static func format(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(value)
    }
}
