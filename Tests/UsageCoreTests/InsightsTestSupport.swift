import Foundation
@testable import UsageCore

/// In-memory file system. Records every call so privacy tests can assert none happened.
final class FakeInsightsFileSystem: InsightsFileSystem, @unchecked Sendable {
    private let lock = NSLock()
    private var files: [String: [String]]
    private var failing: Set<String>
    private var _listCalls = 0
    private var _readCalls = 0
    private let symlinks: Set<String>
    private let failAfterFirstLine: Set<String>
    private var _readPaths: [String] = []
    /// Called at the start of every `listDirectory`.
    var onList: (@Sendable () -> Void)?

    init(files: [String: [String]], failing: Set<String> = [], symlinks: Set<String> = [],
         failAfterFirstLine: Set<String> = []) {
        self.failAfterFirstLine = failAfterFirstLine
        self.files = files
        self.failing = failing
        self.symlinks = symlinks
    }

    var listCalls: Int { lock.withLock { _listCalls } }
    var readCalls: Int { lock.withLock { _readCalls } }
    var readPaths: [String] { lock.withLock { _readPaths } }

    func listDirectory(_ url: URL) throws -> [InsightsDirectoryEntry] {
        lock.withLock { _listCalls += 1 }
        onList?()
        let prefix = url.path.hasSuffix("/") ? url.path : url.path + "/"
        var seen: [String: Bool] = [:]   // name -> isDirectory
        for path in files.keys.sorted() + failing.sorted() where path.hasPrefix(prefix) {
            let rest = path.dropFirst(prefix.count)
            if let slash = rest.firstIndex(of: "/") { seen[String(rest[..<slash])] = true }
            else { seen[String(rest)] = seen[String(rest)] ?? false }
        }
        if seen.isEmpty { throw CocoaError(.fileReadNoSuchFile) }
        return seen.sorted { $0.key < $1.key }.map {
            let child = url.appendingPathComponent($0.key)
            let link = symlinks.contains(child.path)
            return InsightsDirectoryEntry(url: child, isDirectory: $0.value, isSymbolicLink: link,
                                          isRegularFile: !$0.value && !link)
        }
    }

    func forEachLine(at url: URL, _ body: (Data) -> Bool) throws {
        lock.withLock { _readCalls += 1; _readPaths.append(url.path) }
        if failing.contains(url.path) { throw CocoaError(.fileReadCorruptFile) }
        guard let lines = files[url.path] else { throw CocoaError(.fileReadNoSuchFile) }
        for line in lines where !line.isEmpty {
            if !body(Data(line.utf8)) { return }
            if failAfterFirstLine.contains(url.path) { throw CocoaError(.fileReadCorruptFile) }
        }
    }
}

enum Fixture {
    static let home = URL(fileURLWithPath: "/Users/example")
    static let taipei = TimeZone(identifier: "Asia/Taipei")!

    static func date(_ iso: String) -> Date { DateParsing.iso8601(iso)! }

    /// 2026-11-27 12:00 in Taipei, a Friday.
    static let now = date("2026-11-27T12:00:00+08:00")

    static func claudeAssistant(id: String, time: String, input: Int = 10, output: Int = 20, cacheRead: Int = 0,
                                cacheWrite: Int = 0, thinking: Int = 0, model: String = "claude-test-1",
                                sidechain: Bool = false, cwd: String = "/Users/example/app",
                                version: String = "2.0.0", details: Bool = true) -> String {
        let detailsJSON = details ? ",\"output_tokens_details\":{\"thinking_tokens\":\(thinking)}" : ""
        return """
        {"type":"assistant","timestamp":"\(time)","cwd":"\(cwd)","version":"\(version)","isSidechain":\(sidechain),"message":{"id":"\(id)","model":"\(model)","usage":{"input_tokens":\(input),"output_tokens":\(output),"cache_read_input_tokens":\(cacheRead),"cache_creation_input_tokens":\(cacheWrite)\(detailsJSON)}}}
        """
    }

    static func claudeUserTextAndResult(uuid: String, time: String) -> String {
        """
        {"type":"user","uuid":"\(uuid)","timestamp":"\(time)","cwd":"/Users/example/app","version":"2.0.0","isSidechain":false,"message":{"role":"user","content":[{"type":"text","text":"hi"},{"type":"tool_result","tool_use_id":"t9","is_error":false,"content":"ok"}]}}
        """
    }

    static func claudeUserText(uuid: String, time: String, cwd: String = "/Users/example/app") -> String {
        """
        {"type":"user","uuid":"\(uuid)","timestamp":"\(time)","cwd":"\(cwd)","version":"2.0.0","isSidechain":false,"message":{"role":"user","content":"hello"}}
        """
    }

    static func claudeToolResult(uuid: String, time: String, isError: Bool = false, decisionSource: String? = nil) -> String {
        let decision = decisionSource.map { ",\"permissionDecision\":{\"decision\":\"accept\",\"source\":\"\($0)\"}" } ?? ""
        return """
        {"type":"user","uuid":"\(uuid)","timestamp":"\(time)","cwd":"/Users/example/app","version":"2.0.0","isSidechain":false\(decision),"message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"t1","is_error":\(isError),"content":"ok"}]}}
        """
    }

    static func claudeCompact(uuid: String, time: String) -> String {
        """
        {"type":"system","subtype":"compact_boundary","uuid":"\(uuid)","timestamp":"\(time)","compactMetadata":{"trigger":"auto"}}
        """
    }

    static func codexTokens(time: String, input: Int, cached: Int, output: Int, reasoning: Int) -> String {
        """
        {"timestamp":"\(time)","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":\(input),"cached_input_tokens":\(cached),"cache_write_input_tokens":0,"output_tokens":\(output),"reasoning_output_tokens":\(reasoning),"total_tokens":\(input + output)}}}}
        """
    }

    static func codexItem(_ type: String, time: String, extra: String = "") -> String {
        """
        {"timestamp":"\(time)","type":"event_msg","payload":{"type":"item_completed","item":{"type":"\(type)"\(extra)}}}
        """
    }

    static let codexMeta = """
        {"timestamp":"2026-11-20T00:00:00.000Z","type":"session_meta","payload":{"cwd":"/Users/example/cx","cli_version":"0.9.0"}}
        """
    static let codexContext = """
        {"timestamp":"2026-11-20T00:00:01.000Z","type":"turn_context","payload":{"model":"gpt-test","cwd":"/Users/example/cx-turn"}}
        """

    static func claudeAssistantWithTools(id: String, time: String, toolIDs: [String]) -> String {
        let blocks = toolIDs.map { "{\"type\":\"tool_use\",\"id\":\"\($0)\",\"name\":\"Bash\"}" }.joined(separator: ",")
        return """
        {"type":"assistant","timestamp":"\(time)","cwd":"/Users/example/app","version":"2.0.0","isSidechain":false,"message":{"id":"\(id)","model":"claude-test-1","content":[\(blocks)],"usage":{"input_tokens":1,"output_tokens":2,"cache_read_input_tokens":0,"cache_creation_input_tokens":0}}}
        """
    }

    static func event(_ kind: InsightEvent.Kind, _ time: String, tokens: Int = 0, output: Int = 0, reasoning: Int = 0,
                      model: String? = nil, project: String? = nil, version: String? = nil,
                      reasoningReported: Bool? = nil) -> InsightEvent {
        InsightEvent(kind: kind, timestamp: date(time),
                     usage: TokenUsage(input: tokens, output: output, reasoning: reasoning),
                     model: model, project: project, version: version,
                     reasoningReported: reasoningReported ?? (reasoning > 0))
    }
}
