import Foundation

public struct ClaudeCredentials: Sendable {
    public let accessToken: String
    public let expiresAt: Date
    public let rateLimitTier: String?

    /// Reads `claudeAiOauth.{accessToken, expiresAt (ms), rateLimitTier}`.
    public static func parse(_ data: Data) throws(ProviderError) -> ClaudeCredentials {
        let trimmed = Data(String(decoding: data, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines).utf8)
        guard let root = (try? JSONSerialization.jsonObject(with: trimmed)) as? [String: Any],
              let oauth = root["claudeAiOauth"] as? [String: Any],
              let token = oauth["accessToken"] as? String, !token.isEmpty,
              let ms = (oauth["expiresAt"] as? NSNumber)?.doubleValue
        else { throw .formatChanged("claude.credentials") }
        return ClaudeCredentials(accessToken: token,
                                 expiresAt: Date(timeIntervalSince1970: ms / 1000),
                                 rateLimitTier: oauth["rateLimitTier"] as? String)
    }
}

public enum ClaudePlanBadge {
    public static func from(tier: String?) -> String? {
        guard let tier else { return nil }
        switch tier {
        case "default_claude_max_5x": return "MAX 5X"
        case "default_claude_max_20x": return "MAX 20X"
        default: return tier.contains("pro") ? "PRO" : nil
        }
    }
}

public enum ClaudeUsageParser {
    public static func parse(_ data: Data) throws(ProviderError) -> [UsageLimit] {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let items = root["limits"] as? [[String: Any]]
        else { throw .formatChanged("claude.limits") }

        var result: [UsageLimit] = []
        for item in items {
            guard let kind = item["kind"] as? String,
                  let percent = (item["percent"] as? NSNumber)?.doubleValue
            else { continue }
            let resetsAt = (item["resets_at"] as? String).flatMap(DateParsing.iso8601)
            let groupRaw = item["group"] as? String

            let id: String, label: String, group: LimitGroup
            var model: String?
            switch kind {
            case "session":
                (id, label, group) = ("session", String(localized: "5-hour"), .session)
            case "weekly_all":
                (id, label, group) = ("weekly_all", String(localized: "Weekly · all models"), .weekly)
            case "weekly_scoped":
                let name = ((item["scope"] as? [String: Any])?["model"] as? [String: Any])?["display_name"] as? String
                if let name, !name.trimmingCharacters(in: .whitespaces).isEmpty {
                    (id, label, group) = ("weekly_scoped:\(name)", String(localized: "Weekly · \(name)"), .weekly)
                    model = name
                } else {
                    (id, label, group) = ("weekly_scoped", String(localized: "Weekly · other models"), .weekly)
                    model = String(localized: "Other models")
                }
            default:
                (id, label, group) = (kind, kind, groupRaw.flatMap(LimitGroup.init(rawValue:)) ?? .other)
            }
            result.append(UsageLimit(id: id, label: label, group: group, percentUsed: percent, resetsAt: resetsAt,
                                     model: model))
        }
        // Every entry unparseable (or none) means the format likely changed, not that usage is empty.
        if result.isEmpty { throw .formatChanged("claude.limits") }
        return result
    }
}
