import Foundation

public struct CodexAuth: Sendable {
    public let accessToken: String
    public let accountId: String

    /// Reads `tokens.access_token` and `tokens.account_id`.
    public static func parse(_ data: Data) throws(ProviderError) -> CodexAuth {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let tokens = root["tokens"] as? [String: Any],
              let token = tokens["access_token"] as? String, !token.isEmpty,
              let account = tokens["account_id"] as? String, !account.isEmpty
        else { throw .authExpired }
        return CodexAuth(accessToken: token, accountId: account)
    }
}

enum CodexWindow {
    static func describe(seconds: Int) -> (label: String, group: LimitGroup) {
        switch seconds {
        case 18000: (String(localized: "5-hour"), .session)
        case 604800: (String(localized: "Weekly"), .weekly)
        default: (String(localized: "\(Int((Double(seconds) / 3600).rounded()))h window"), .other)
        }
    }

    static func limit(id: String, usedPercent: Double, seconds: Int, resetsAt: Date?) -> UsageLimit {
        let (label, group) = describe(seconds: seconds)
        return UsageLimit(id: id, label: label, group: group, percentUsed: usedPercent,
                          resetsAt: resetsAt, windowSeconds: seconds)
    }
}

public enum CodexPlanBadge {
    public static func from(planType: String?) -> String? {
        guard let planType, !planType.isEmpty else { return nil }
        switch planType {
        case "prolite": return "PRO LITE"
        case "plus": return "PLUS"
        case "pro": return "PRO"
        default: return planType.uppercased().replacingOccurrences(of: "_", with: " ")
        }
    }
}

public enum CodexUsageParser {
    public static func parse(_ data: Data) throws(ProviderError) -> (planBadge: String?, limits: [UsageLimit]) {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let rateLimit = root["rate_limit"] as? [String: Any]
        else { throw .formatChanged("codex.rate_limit") }

        var limits: [UsageLimit] = []
        for (key, id) in [("primary_window", "primary"), ("secondary_window", "secondary")] {
            guard let raw = rateLimit[key], !(raw is NSNull) else { continue }
            guard let window = raw as? [String: Any],
                  let used = (window["used_percent"] as? NSNumber)?.doubleValue,
                  let seconds = (window["limit_window_seconds"] as? NSNumber)?.intValue
            else { throw .formatChanged("codex.rate_limit.\(key)") }
            let resetsAt = (window["reset_at"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) }
            limits.append(CodexWindow.limit(id: id, usedPercent: used, seconds: seconds, resetsAt: resetsAt))
        }
        guard !limits.isEmpty else { throw .formatChanged("codex.rate_limit") }
        return (CodexPlanBadge.from(planType: root["plan_type"] as? String), limits)
    }
}

public enum CodexLogParser {
    private static let maxFiles = 5
    private static let maxScanBytes = 8 * 1024 * 1024

    public static func latest(sessionsDir: URL, chunkSize: Int = 256 * 1024) -> (limits: [UsageLimit], loggedAt: Date)? {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: sessionsDir,
                                             includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey],
                                             options: [.skipsHiddenFiles])
        else { return nil }

        var files: [(url: URL, modified: Date)] = []
        for case let url as URL in enumerator where url.pathExtension == "jsonl" {
            guard let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .isRegularFileKey]),
                  values.isRegularFile == true
            else { continue }
            files.append((url, values.contentModificationDate ?? .distantPast))
        }
        files.sort { $0.modified > $1.modified }

        for file in files.prefix(maxFiles) {
            if let found = scan(file: file.url, modified: file.modified, chunkSize: max(chunkSize, 1)) { return found }
        }
        return nil
    }

    /// Reads the file backward in chunks, carrying the partial line across chunk boundaries.
    private static func scan(file: URL, modified: Date, chunkSize: Int) -> (limits: [UsageLimit], loggedAt: Date)? {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        guard let size = try? handle.seekToEnd() else { return nil }

        var offset = size
        var scanned = 0
        var carry = Data()   // bytes of the line that continues into the chunk before it
        while offset > 0, scanned < maxScanBytes {
            let length = min(UInt64(chunkSize), offset)
            offset -= length
            guard (try? handle.seek(toOffset: offset)) != nil,
                  let chunk = try? handle.read(upToCount: Int(length)), !chunk.isEmpty
            else { return nil }
            scanned += chunk.count

            var buffer = chunk
            buffer.append(carry)
            var end = buffer.endIndex
            // The first segment may be incomplete (starts before this chunk) unless we are at file start.
            while let newline = buffer[buffer.startIndex..<end].lastIndex(of: UInt8(ascii: "\n")) {
                if let found = parse(line: buffer[(newline + 1)..<end], modified: modified) { return found }
                end = newline
            }
            carry = Data(buffer[buffer.startIndex..<end])
        }
        if offset == 0, !carry.isEmpty, let found = parse(line: carry[...], modified: modified) { return found }
        return nil
    }

    private static func parse(line: Data.SubSequence, modified: Date) -> (limits: [UsageLimit], loggedAt: Date)? {
        guard line.range(of: Data("rate_limits".utf8)) != nil,
              let object = try? JSONSerialization.jsonObject(with: Data(line)),
              let rateLimits = findRateLimits(in: object),
              case let limits = limits(from: rateLimits), !limits.isEmpty
        else { return nil }
        let stamp = ((object as? [String: Any])?["timestamp"] as? String).flatMap(DateParsing.iso8601)
        return (limits, stamp ?? modified)
    }
    private static func findRateLimits(in value: Any) -> [String: Any]? {
        if let dict = value as? [String: Any] {
            if let found = dict["rate_limits"] as? [String: Any] { return found }
            for child in dict.values {
                if let found = findRateLimits(in: child) { return found }
            }
        } else if let array = value as? [Any] {
            for child in array {
                if let found = findRateLimits(in: child) { return found }
            }
        }
        return nil
    }

    private static func limits(from rateLimits: [String: Any]) -> [UsageLimit] {
        var result: [UsageLimit] = []
        for id in ["primary", "secondary"] {
            guard let window = rateLimits[id] as? [String: Any],
                  let used = (window["used_percent"] as? NSNumber)?.doubleValue,
                  let minutes = (window["window_minutes"] as? NSNumber)?.intValue
            else { continue }
            let resetsAt = (window["resets_at"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) }
            result.append(CodexWindow.limit(id: id, usedPercent: used, seconds: minutes * 60, resetsAt: resetsAt))
        }
        return result
    }
}
