import Foundation

public enum AntigravityProcess {
    /// Finds Antigravity's language server in `ps -x -U <uid> -o pid=,args=` output. Only executables named
    /// `language_server` or `language_server_*` are candidates. A candidate has an "Antigravity path" when its
    /// executable path (text before the first ` --`) has a component starting with `Antigravity` and ending with
    /// `.app` (case-sensitive match). The best tier wins, first match within a tier:
    /// 1. Antigravity path with an argv `--csrf_token` -> (pid, token)
    /// 2. Antigravity path, token-less, with `--subclient_type hub` / `--subclient_type=hub` -> (pid, nil)
    /// 3. Antigravity path, token-less -> (pid, nil); hub mode keeps the token in the process environment,
    ///    see `envToken(psEnvOutput:)`
    /// 4. Non-Antigravity path with an argv `--csrf_token` -> (pid, token), for old or unbundled installs
    /// 5. Otherwise nil. Non-Antigravity token-less lines are never chosen, so other Codeium-based IDEs
    ///    (Windsurf etc.) are never picked and their environment never read.
    public static func parse(psOutput: String) -> (pid: Int32, csrfToken: String?)? {
        var antigravityToken: (Int32, String)?
        var antigravityHub: Int32?
        var antigravityPlain: Int32?
        var otherToken: (Int32, String)?
        for line in psOutput.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard let space = trimmed.firstIndex(where: \.isWhitespace),
                  let pid = Int32(trimmed[..<space]) else { continue }
            let args = trimmed[space...].trimmingCharacters(in: .whitespaces)
            // Executable path = everything before the first flag.
            let executable = args.range(of: " --").map { String(args[..<$0.lowerBound]) } ?? args
            let components = executable.split(separator: "/").map(String.init)
            let name = components.last ?? executable
            guard name == "language_server" || name.hasPrefix("language_server_") else { continue }
            let token = csrfToken(in: args)
            if components.contains(where: { $0.hasPrefix("Antigravity") && $0.hasSuffix(".app") }) {
                if let token {
                    if antigravityToken == nil { antigravityToken = (pid, token) }
                } else {
                    if antigravityPlain == nil { antigravityPlain = pid }
                    if antigravityHub == nil, isHub(args) { antigravityHub = pid }
                }
            } else if let token, otherToken == nil {
                otherToken = (pid, token)
            }
        }
        if let found = antigravityToken { return (found.0, found.1) }
        if let pid = antigravityHub ?? antigravityPlain { return (pid, nil) }
        if let found = otherToken { return (found.0, found.1) }
        return nil
    }

    private static func isHub(_ args: String) -> Bool {
        let parts = args.split(whereSeparator: \.isWhitespace).map(String.init)
        for (index, part) in parts.enumerated() {
            if part == "--subclient_type=hub" { return true }
            if part == "--subclient_type", index + 1 < parts.count, parts[index + 1] == "hub" { return true }
        }
        return false
    }

    /// Extracts the last `ANTIGRAVITY_SERVER_CSRF_TOKEN=` value from `ps -E -ww -o args= -p <pid>` output.
    public static func envToken(psEnvOutput: String) -> String? {
        let key = "ANTIGRAVITY_SERVER_CSRF_TOKEN="
        var found: String?
        for part in psEnvOutput.split(whereSeparator: \.isWhitespace) where part.hasPrefix(key) {
            let value = String(part.dropFirst(key.count))
            found = value.isEmpty ? nil : value
        }
        return found
    }

    private static func csrfToken(in args: String) -> String? {
        let parts = args.split(whereSeparator: \.isWhitespace).map(String.init)
        for (index, part) in parts.enumerated() {
            if part == "--csrf_token", index + 1 < parts.count { return parts[index + 1] }
            if part.hasPrefix("--csrf_token="), part.count > "--csrf_token=".count {
                return String(part.dropFirst("--csrf_token=".count))
            }
        }
        return nil
    }

    /// Extracts `127.0.0.1:<port> (LISTEN)` ports in order of appearance.
    public static func ports(lsofOutput: String) -> [Int] {
        var result: [Int] = []
        for line in lsofOutput.split(whereSeparator: \.isNewline) where line.contains("(LISTEN)") {
            guard let range = line.range(of: "127.0.0.1:") else { continue }
            let digits = line[range.upperBound...].prefix(while: \.isNumber)
            if let port = Int(digits), !result.contains(port) { result.append(port) }
        }
        return result
    }
}

public enum AntigravityParser {
    /// `knownWindows` maps limit id to the classification made when the window was first seen, so a weekly
    /// limit stays weekly as its reset gets close. New ids are session only if they reset within 6 hours.
    public static func parse(_ data: Data, now: Date, knownWindows: [String: LimitGroup] = [:]) throws(ProviderError) -> (planBadge: String?, limits: [UsageLimit]) {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw .formatChanged("antigravity.json")
        }
        let status = root["userStatus"] as? [String: Any]
        guard let configs = (status?["cascadeModelConfigData"] as? [String: Any])?["clientModelConfigs"] as? [[String: Any]] else {
            throw .formatChanged("antigravity.models")
        }

        // Gemini is decided by the structured modelId, never the display label. No config carrying a modelId at
        // all means the response shape changed.
        if !configs.isEmpty && !configs.contains(where: { $0["modelId"] is String }) {
            throw .formatChanged("antigravity.modelId")
        }
        let geminiConfigs = configs.filter { ($0["modelId"] as? String)?.hasPrefix("gemini-") == true }

        var groups: [String: (family: String, reset: String, date: Date, used: Double)] = [:]
        var sawResetTime = false
        for config in geminiConfigs {
            guard let label = config["label"] as? String,
                  let quota = config["quotaInfo"] as? [String: Any],
                  let resetString = quota["resetTime"] as? String else { continue }
            sawResetTime = true
            guard let resetDate = DateParsing.iso8601(resetString) else { continue }
            // proto3 JSON omits zero values: no remainingFraction means fully used.
            let remaining = (quota["remainingFraction"] as? NSNumber)?.doubleValue ?? 0
            let used = min(100, max(0, (1 - remaining) * 100))
            let family = familyName(label)
            let key = "\(family)|\(resetString)"
            groups[key] = (family, resetString, resetDate, max(used, groups[key]?.used ?? 0))
        }

        // Models carried a resetTime but none parsed: the format changed, not "no quota".
        if sawResetTime && groups.isEmpty { throw .formatChanged("antigravity.resetTime") }

        let limits = groups.map { key, group -> UsageLimit in
            let isSession = (knownWindows[key] ?? (group.date.timeIntervalSince(now) <= 21600 ? .session : .weekly)) == .session
            return UsageLimit(id: key,
                              label: isSession ? String(localized: "\(group.family) · 5-hour") : String(localized: "\(group.family) · Weekly"),
                              group: isSession ? .session : .weekly,
                              percentUsed: group.used,
                              resetsAt: group.date)
        }.sorted { $0.label < $1.label }

        var badge: String?
        if let tier = (status?["userTier"] as? [String: Any])?["name"] as? String {
            let name = tier.hasPrefix("Google AI ") ? String(tier.dropFirst("Google AI ".count)) : tier
            badge = name.isEmpty ? nil : name.uppercased()
        }
        return (badge, limits)
    }

    /// "Claude Opus 5.5 (High)" -> "Claude Opus 5.5"
    private static func familyName(_ label: String) -> String {
        let trimmed = label.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasSuffix(")"), let open = trimmed.range(of: " (", options: .backwards) else { return trimmed }
        return String(trimmed[..<open.lowerBound])
    }
}
