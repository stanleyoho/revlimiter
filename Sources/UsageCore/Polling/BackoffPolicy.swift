import Foundation

public enum BackoffPolicy {
    public static func baseInterval(for provider: ProviderID) -> TimeInterval {
        provider == .antigravity ? 300 : 30
    }

    public static func retryBase(for _: ProviderID) -> TimeInterval {
        30
    }

    public static func interval(afterFailures n: Int, retryAfter: TimeInterval?, base: TimeInterval = 30,
                                retryBase: TimeInterval? = nil) -> TimeInterval {
        let retryBase = retryBase ?? base
        let backoff: TimeInterval = n <= 0 ? base : min(600, retryBase * pow(2, Double(min(n, 20))))
        guard let retryAfter else { return backoff }
        return max(backoff, min(retryAfter, 600))
    }
}
