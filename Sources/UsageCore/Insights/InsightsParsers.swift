import Foundation

/// A real JSON integer; `true`/`false` and missing values are nil.
private func integer(_ any: Any?) -> Int? {
    guard let n = any as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() else { return nil }
    return n.intValue
}

/// Token counts: missing, boolean or negative become 0.
private func int(_ any: Any?) -> Int { max(0, integer(any) ?? 0) }

private func string(_ any: Any?) -> String? {
    guard let s = any as? String, !s.isEmpty else { return nil }
    return s
}

private func object(_ data: Data) -> [String: Any]? {
    (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
}

/// Claude Code `~/.claude/projects/*/*.jsonl`. One instance per file.
/// Reads only timestamps, token counts, model, tool results, project, version and flags;
/// message text is never copied out of the parsed line.
public struct ClaudeInsightsParser {
    private var replyIndex: [String: Int] = [:]
    private var seenToolCalls = Set<String>()
    private var events: [InsightEvent] = []

    public init() {}

    public static func parse(lines: [String]) -> [InsightEvent] {
        var parser = ClaudeInsightsParser()
        for line in lines { parser.consume(Data(line.utf8)) }
        return parser.finish()
    }

    public mutating func consume(_ line: Data) {
        let isAssistant = lineContains(line, "\"type\":\"assistant\"")
        let isUser = !isAssistant && lineContains(line, "\"type\":\"user\"")
        let isCompact = !isAssistant && !isUser
            && (lineContains(line, "compact_boundary") || lineContains(line, "compactMetadata"))
        guard isAssistant || isUser || isCompact, let d = object(line),
              let ts = (d["timestamp"] as? String).flatMap(DateParsing.iso8601) else { return }
        let project = string(d["cwd"])
        let version = string(d["version"])
        let sidechain = d["isSidechain"] as? Bool ?? false

        switch d["type"] as? String {
        case "assistant":
            guard let message = d["message"] as? [String: Any],
                  let usageObj = message["usage"] as? [String: Any] else { return }
            let model = string(message["model"])
            if model == "<synthetic>" { return }
            let details = usageObj["output_tokens_details"] as? [String: Any]
            let usage = TokenUsage(input: int(usageObj["input_tokens"]),
                                   cacheRead: int(usageObj["cache_read_input_tokens"]),
                                   cacheWrite: int(usageObj["cache_creation_input_tokens"]),
                                   output: int(usageObj["output_tokens"]),
                                   reasoning: int(details?["thinking_tokens"]))
            let id = string(message["id"])
            // Tool calls are counted per tool_use id, before the reply merge below, because later
            // lines of the same reply carry the later content blocks.
            if let blocks = message["content"] as? [[String: Any]] {
                for b in blocks where b["type"] as? String == "tool_use" {
                    guard let callID = string(b["id"]), seenToolCalls.insert(callID).inserted else { continue }
                    events.append(InsightEvent(kind: .toolCall, timestamp: ts, project: project,
                                               version: version, dedupeKey: "tc:" + callID))
                }
            }
            // One API reply is written as several lines (one per content block) with growing usage.
            if let id, let at = replyIndex[id] {
                events[at].usage = events[at].usage.fieldwiseMax(usage)
                return
            }
            if let id { replyIndex[id] = events.count }
            events.append(InsightEvent(kind: .reply(isSidechain: sidechain), timestamp: ts, usage: usage,
                                       model: model, project: project, version: version,
                                       dedupeKey: id.map { "m:" + $0 },
                                       reasoningReported: integer(details?["thinking_tokens"]) != nil))
        case "user":
            if d["isMeta"] as? Bool == true || d["isCompactSummary"] as? Bool == true { return }
            let key = string(d["uuid"]).map { "u:" + $0 }
            let content = (d["message"] as? [String: Any])?["content"]
            var results: [Bool] = []
            var hasPrompt = false
            if content is String {
                hasPrompt = true
            } else if let blocks = content as? [[String: Any]] {
                for b in blocks {
                    switch b["type"] as? String {
                    case "tool_result": results.append(!(b["is_error"] as? Bool ?? false))
                    case "text", "image": hasPrompt = true
                    default: break
                    }
                }
            }
            // A line can carry both the user's text and tool results; both are recorded.
            if hasPrompt && !sidechain {
                events.append(InsightEvent(kind: .userMessage, timestamp: ts, project: project,
                                           version: version, dedupeKey: key))
            }
            for (i, ok) in results.enumerated() {
                events.append(InsightEvent(kind: .toolResult(success: ok), timestamp: ts, project: project,
                                           version: version, dedupeKey: key.map { "\($0)#\(i)" }))
            }
            if !results.isEmpty, let pd = d["permissionDecision"] as? [String: Any] {
                // Decisions made by config (mode, rule, classifier) are automatic; the rest were the user's.
                let auto = (pd["source"] as? String) == "config"
                events.append(InsightEvent(kind: .approval(auto: auto), timestamp: ts, project: project,
                                           version: version, dedupeKey: key.map { "\($0)#pd" }))
            }
        case "system":
            if d["compactMetadata"] != nil || (d["subtype"] as? String) == "compact_boundary" {
                events.append(InsightEvent(kind: .compaction, timestamp: ts, project: project,
                                           version: version, dedupeKey: string(d["uuid"]).map { "c:" + $0 }))
            }
        default: break
        }
    }

    public func finish() -> [InsightEvent] { events }
}

/// Codex `~/.codex/sessions/**/rollout-*.jsonl`. One instance per file.
public struct CodexInsightsParser {
    private var events: [InsightEvent] = []
    private var model: String?
    private var project: String?
    private var version: String?
    private var previous = TokenUsage.zero

    public init() {}

    public static func parse(lines: [String]) -> [InsightEvent] {
        var parser = CodexInsightsParser()
        for line in lines { parser.consume(Data(line.utf8)) }
        return parser.finish()
    }

    private static func map(_ u: [String: Any]) -> TokenUsage {
        let cached = int(u["cached_input_tokens"])
        let written = int(u["cache_write_input_tokens"])
        // OpenAI counts cached input inside input_tokens; split it out so nothing is counted twice.
        return TokenUsage(input: max(0, int(u["input_tokens"]) - cached - written), cacheRead: cached,
                          cacheWrite: written, output: int(u["output_tokens"]),
                          reasoning: int(u["reasoning_output_tokens"]))
    }

    public mutating func consume(_ line: Data) {
        guard lineContains(line, "\"type\":\"token_count\"") || lineContains(line, "\"type\":\"item_completed\"")
                || lineContains(line, "\"type\":\"turn_context\"") || lineContains(line, "\"type\":\"session_meta\"")
                || lineContains(line, "\"type\":\"compacted\""),
              let d = object(line) else { return }
        // `compacted` markers need nothing from the payload.
        let payload = d["payload"] as? [String: Any] ?? [:]
        let ts = (d["timestamp"] as? String).flatMap(DateParsing.iso8601)
        switch d["type"] as? String {
        case "session_meta":
            version = string(payload["cli_version"]) ?? version
            project = project ?? string(payload["cwd"])
        case "turn_context":
            model = string(payload["model"]) ?? model
            project = string(payload["cwd"]) ?? project
        case "compacted":
            if let ts { events.append(event(.compaction, ts)) }
        case "event_msg":
            guard let ts else { return }
            switch payload["type"] as? String {
            case "token_count":
                guard let info = payload["info"] as? [String: Any],
                      let total = info["total_token_usage"] as? [String: Any] else { return }
                let current = Self.map(total)
                let delta: TokenUsage
                if current.total < previous.total {
                    // The running total shrank: a fresh counter, so take it as is.
                    delta = current
                } else {
                    delta = TokenUsage(input: max(0, current.input - previous.input),
                                       cacheRead: max(0, current.cacheRead - previous.cacheRead),
                                       cacheWrite: max(0, current.cacheWrite - previous.cacheWrite),
                                       output: max(0, current.output - previous.output),
                                       reasoning: max(0, current.reasoning - previous.reasoning))
                }
                previous = current
                if !delta.isZero {
                    var e = event(.tokens, ts)
                    e.usage = delta
                    e.reasoningReported = integer(total["reasoning_output_tokens"]) != nil
                    // One request's own output, not the difference of running totals.
                    e.requestOutput = (info["last_token_usage"] as? [String: Any]).map { int($0["output_tokens"]) }
                    events.append(e)
                }
            case "item_completed":
                guard let item = payload["item"] as? [String: Any] else { return }
                switch item["type"] as? String {
                case "UserMessage": events.append(event(.userMessage, ts))
                case "AgentMessage": events.append(event(.reply(isSidechain: false), ts))
                case "CommandExecution":
                    events.append(event(.toolCall, ts))
                    // No integer exit code means the outcome is unknown: no result is recorded.
                    if let code = integer(item["exit_code"]) {
                        events.append(event(.toolResult(success: code == 0), ts))
                    }
                default: break
                }
            default: break
            }
        default: break
        }
    }

    private func event(_ kind: InsightEvent.Kind, _ ts: Date) -> InsightEvent {
        InsightEvent(kind: kind, timestamp: ts, model: model, project: project, version: version)
    }

    public func finish() -> [InsightEvent] { events }
}

private func finiteDouble(_ any: Any?) -> Double? {
    guard let n = any as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(), n.doubleValue.isFinite else { return nil }
    return n.doubleValue
}

/// Gemini (Antigravity) `history.jsonl`: only `timestamp` (milliseconds) and `workspace` are read.
public enum GeminiInsightsParser {
    public static func parse(line: Data) -> InsightEvent? {
        guard let d = object(line), let ms = integer(d["timestamp"]).map(Double.init) ?? finiteDouble(d["timestamp"]),
              ms.isFinite, ms > 0 else { return nil }
        return InsightEvent(kind: .activity, timestamp: Date(timeIntervalSince1970: ms / 1000),
                            project: string(d["workspace"]))
    }

    public static func parse(lines: [String]) -> [InsightEvent] {
        lines.compactMap { parse(line: Data($0.utf8)) }
    }
}
