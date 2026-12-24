import Foundation

enum AgyUsageParser {
    private struct Status: Decodable {
        let status: String
    }

    private struct Response: Decodable {
        let command: Command?
        struct Command: Decodable {
            let data: Groups
        }
        struct Groups: Decodable {
            let groups: [Group]
        }
        struct Group: Decodable {
            let buckets: [Bucket]
        }
    }

    private struct Bucket: Decodable {
        let id: String
        let window: String?
        let fraction: Double?
        let reset: Date?
        let hasAmount: Bool

        enum Keys: String, CodingKey {
            case id, window, remaining_fraction, reset_time, remaining_amount
        }

        init(from decoder: Decoder) throws {
            let fields = try decoder.container(keyedBy: Keys.self)
            id = (try? fields.decode(String.self, forKey: .id)) ?? ""
            window = id.hasPrefix("gemini-") ? try fields.decodeIfPresent(String.self, forKey: .window) : nil
            guard window == "5h" || window == "weekly" else {
                fraction = nil
                reset = nil
                hasAmount = false
                return
            }
            fraction = fields.contains(.remaining_fraction) ? try fields.decode(Double.self, forKey: .remaining_fraction) : nil
            reset = fields.contains(.reset_time) ? try fields.decode(Date.self, forKey: .reset_time) : nil
            hasAmount = fields.contains(.remaining_amount)
        }
    }

    static func parse(_ data: Data, now: Date) throws(ProviderError) -> ProviderSnapshot {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let invalid = ProviderError.formatChanged("agy")
        guard let status = try? decoder.decode(Status.self, from: data) else { throw invalid }
        guard status.status == "SUCCESS" else { throw .network("agy") }
        guard let response = try? decoder.decode(Response.self, from: data) else { throw invalid }
        guard let groups = response.command?.data.groups else { throw invalid }
        var limits: [UsageLimit] = []
        var unknown = false
        for bucket in groups.flatMap(\.buckets) where bucket.id.hasPrefix("gemini-") {
            guard bucket.window == "5h" || bucket.window == "weekly" else {
                unknown = true
                continue
            }
            if bucket.fraction == nil && bucket.hasAmount { continue }
            guard bucket.fraction != nil || bucket.reset != nil else { throw invalid }
            let remaining = bucket.fraction ?? 0
            let session = bucket.window == "5h"
            limits.append(UsageLimit(id: bucket.id, label: session ? String(localized: "5-hour") : String(localized: "Weekly"),
                                     group: session ? .session : .weekly, percentUsed: min(100, max(0, (1 - remaining) * 100)),
                                     resetsAt: bucket.reset, windowSeconds: session ? 18000 : 604800))
        }
        if limits.isEmpty && unknown { throw invalid }
        limits.sort { $0.group == .session && $1.group == .weekly }
        return ProviderSnapshot(provider: .antigravity, planBadge: nil, limits: limits, fetchedAt: now, note: nil)
    }
}
