import Foundation

public enum BackoffPolicy {
    public static func interval(afterFailures n: Int, retryAfter: TimeInterval?) -> TimeInterval {
        let base: TimeInterval = n <= 0 ? 30 : min(600, 30 * pow(2, Double(min(n, 20))))
        guard let retryAfter else { return base }
        return max(base, min(retryAfter, 600))
    }
}
