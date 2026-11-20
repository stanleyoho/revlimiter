import Foundation

public enum BackoffPolicy {
    public static func baseInterval(for id: ProviderID) -> TimeInterval {
        id == .claude ? 60 : 30
    }

    public static func interval(afterFailures n: Int, retryAfter: TimeInterval?, base: TimeInterval = 30) -> TimeInterval {
        let backoff: TimeInterval = n <= 0 ? base : min(600, base * pow(2, Double(min(n, 20))))
        guard let retryAfter else { return backoff }
        return max(backoff, min(retryAfter, 600))
    }
}
