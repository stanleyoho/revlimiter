import Foundation

public enum BackoffPolicy {
    public static func baseInterval(for provider: ProviderID) -> TimeInterval {
        provider == .antigravity ? 300 : 30
    }

    public static func interval(afterFailures n: Int, retryAfter: TimeInterval?, base: TimeInterval = 30) -> TimeInterval {
        let retryBase = base == 300 ? 30 : base
        let backoff: TimeInterval = n <= 0 ? base : min(600, retryBase * pow(2, Double(min(n, 20))))
        guard let retryAfter else { return backoff }
        return max(backoff, min(retryAfter, 600))
    }
}
