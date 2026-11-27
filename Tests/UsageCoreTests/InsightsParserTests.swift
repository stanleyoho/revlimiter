import Foundation
import Testing
@testable import UsageCore

@Suite struct InsightsParserTests {
    @Test func claudeAssistantBecomesReplyWithTokens() throws {
        let events = ClaudeInsightsParser.parse(lines: [
            Fixture.claudeAssistant(id: "m1", time: "2026-11-20T10:00:00.000Z", input: 10, output: 20,
                                    cacheRead: 100, cacheWrite: 5, thinking: 8),
        ])
        let e = try #require(events.first)
        #expect(events.count == 1)
        #expect(e.kind == .reply(isSidechain: false))
        #expect(e.usage == TokenUsage(input: 10, cacheRead: 100, cacheWrite: 5, output: 20, reasoning: 8))
        #expect(e.model == "claude-test-1")
        #expect(e.project == "/Users/example/app")
        #expect(e.version == "2.0.0")
        #expect(e.timestamp == Fixture.date("2026-11-20T10:00:00Z"))
    }

    @Test func claudeLinesOfOneReplyMergeIntoOne() {
        let events = ClaudeInsightsParser.parse(lines: [
            Fixture.claudeAssistant(id: "m1", time: "2026-11-20T10:00:00.000Z", output: 5),
            Fixture.claudeAssistant(id: "m1", time: "2026-11-20T10:00:01.000Z", output: 40),
        ])
        #expect(events.count == 1)
        #expect(events[0].usage.output == 40)
    }

    @Test func claudeSidechainAndUserLines() {
        let events = ClaudeInsightsParser.parse(lines: [
            Fixture.claudeAssistant(id: "s1", time: "2026-11-20T10:00:00.000Z", model: "claude-sub", sidechain: true),
            Fixture.claudeUserText(uuid: "u1", time: "2026-11-20T10:01:00.000Z"),
            Fixture.claudeToolResult(uuid: "u2", time: "2026-11-20T10:02:00.000Z", decisionSource: "config"),
            Fixture.claudeToolResult(uuid: "u3", time: "2026-11-20T10:03:00.000Z", isError: true, decisionSource: "user_temporary"),
            Fixture.claudeCompact(uuid: "c1", time: "2026-11-20T10:04:00.000Z"),
        ])
        let kinds = events.map(\.kind)
        #expect(kinds == [
            .reply(isSidechain: true), .userMessage,
            .toolResult(success: true), .approval(auto: true),
            .toolResult(success: false), .approval(auto: false),
            .compaction,
        ])
    }

    @Test func claudeSkipsMalformedAndIrrelevantLines() {
        let events = ClaudeInsightsParser.parse(lines: [
            "not json at all",
            "{\"type\":\"assistant\",",
            "{\"type\":\"attachment\",\"timestamp\":\"2026-11-20T10:00:00.000Z\"}",
            "{\"type\":\"assistant\",\"message\":{}}",
            Fixture.claudeAssistant(id: "ok", time: "2026-11-20T10:00:00.000Z"),
        ])
        #expect(events.count == 1)
    }

    @Test func codexTokensAreDeltasOfTheRunningTotal() {
        let events = CodexInsightsParser.parse(lines: [
            Fixture.codexMeta, Fixture.codexContext,
            Fixture.codexTokens(time: "2026-11-20T10:00:00.000Z", input: 100, cached: 60, output: 10, reasoning: 4),
            Fixture.codexTokens(time: "2026-11-20T10:00:05.000Z", input: 100, cached: 60, output: 10, reasoning: 4),
            Fixture.codexTokens(time: "2026-11-20T10:01:00.000Z", input: 250, cached: 160, output: 30, reasoning: 10),
        ])
        let tokens = events.filter { $0.kind == .tokens }
        #expect(tokens.count == 2)   // the repeated total adds nothing
        #expect(tokens[0].usage == TokenUsage(input: 40, cacheRead: 60, cacheWrite: 0, output: 10, reasoning: 4))
        #expect(tokens[1].usage == TokenUsage(input: 50, cacheRead: 100, cacheWrite: 0, output: 20, reasoning: 6))
        #expect(tokens[0].model == "gpt-test")
        #expect(tokens[0].project == "/Users/example/cx-turn")
        #expect(tokens[0].version == "0.9.0")
    }

    @Test func codexItemsAndCompaction() {
        let events = CodexInsightsParser.parse(lines: [
            Fixture.codexItem("UserMessage", time: "2026-11-20T10:00:00.000Z"),
            Fixture.codexItem("AgentMessage", time: "2026-11-20T10:00:01.000Z"),
            Fixture.codexItem("CommandExecution", time: "2026-11-20T10:00:02.000Z", extra: ",\"exit_code\":0"),
            Fixture.codexItem("CommandExecution", time: "2026-11-20T10:00:03.000Z", extra: ",\"exit_code\":2"),
            Fixture.codexItem("Reasoning", time: "2026-11-20T10:00:04.000Z"),
            "{\"timestamp\":\"2026-11-20T10:00:05.000Z\",\"type\":\"compacted\",\"payload\":{}}",
            "garbage",
        ])
        #expect(events.map(\.kind) == [
            .userMessage, .reply(isSidechain: false),
            .toolCall, .toolResult(success: true), .toolCall, .toolResult(success: false), .compaction,
        ])
    }

    @Test func codexCommandWithoutIntegerExitCodeHasNoResult() {
        let events = CodexInsightsParser.parse(lines: [
            Fixture.codexItem("CommandExecution", time: "2026-11-20T10:00:00.000Z"),
            Fixture.codexItem("CommandExecution", time: "2026-11-20T10:00:01.000Z", extra: ",\"exit_code\":null"),
            Fixture.codexItem("CommandExecution", time: "2026-11-20T10:00:02.000Z", extra: ",\"exit_code\":true"),
            Fixture.codexItem("CommandExecution", time: "2026-11-20T10:00:03.000Z", extra: ",\"exit_code\":0"),
        ])
        #expect(events.map(\.kind) == [.toolCall, .toolCall, .toolCall, .toolCall, .toolResult(success: true)])
    }

    @Test func claudeToolUseBlocksBecomeCallsOncePerID() {
        let events = ClaudeInsightsParser.parse(lines: [
            Fixture.claudeAssistantWithTools(id: "m1", time: "2026-11-20T10:00:00.000Z", toolIDs: ["a", "b"]),
            Fixture.claudeAssistantWithTools(id: "m1", time: "2026-11-20T10:00:01.000Z", toolIDs: ["b", "c"]),
        ])
        #expect(events.filter { $0.kind == .toolCall }.count == 3)   // a, b, c
        #expect(events.filter { $0.kind == .reply(isSidechain: false) }.count == 1)
        #expect(events.filter { $0.kind == .toolResult(success: true) }.isEmpty)
    }

    @Test func codexCounterOnlyResetsWhenTotalShrinks() {
        let events = CodexInsightsParser.parse(lines: [
            Fixture.codexTokens(time: "2026-11-20T10:00:00.000Z", input: 100, cached: 50, output: 20, reasoning: 10),
            // cached share fell while the total grew: each field is clamped at 0, no reset
            Fixture.codexTokens(time: "2026-11-20T10:01:00.000Z", input: 200, cached: 40, output: 30, reasoning: 10),
            // total shrank: a fresh counter, taken as is
            Fixture.codexTokens(time: "2026-11-20T10:02:00.000Z", input: 30, cached: 10, output: 5, reasoning: 1),
        ])
        let t = events.filter { $0.kind == .tokens }
        #expect(t.count == 3)
        #expect(t[1].usage == TokenUsage(input: 110, cacheRead: 0, cacheWrite: 0, output: 10, reasoning: 0))
        #expect(t[2].usage == TokenUsage(input: 20, cacheRead: 10, cacheWrite: 0, output: 5, reasoning: 1))
    }

    @Test func codexRequestOutputComesFromLastTokenUsage() {
        let line = """
        {"timestamp":"2026-11-20T10:00:00.000Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":100,"cached_input_tokens":0,"output_tokens":900,"reasoning_output_tokens":0},"last_token_usage":{"input_tokens":10,"cached_input_tokens":0,"output_tokens":77,"reasoning_output_tokens":0}}}}
        """
        let e = CodexInsightsParser.parse(lines: [line])
        #expect(e.first?.usage.output == 900)
        #expect(e.first?.requestOutput == 77)
    }

    @Test func prefiltersKeepCompactionMarkers() {
        let claude = ClaudeInsightsParser.parse(lines: [
            "{\"type\":\"system\",\"timestamp\":\"2026-11-20T10:00:00.000Z\",\"compactMetadata\":{\"trigger\":\"auto\"}}",
        ])
        #expect(claude.map(\.kind) == [.compaction])
        let codex = CodexInsightsParser.parse(lines: [
            "{\"timestamp\":\"2026-11-20T10:00:00.000Z\",\"type\":\"compacted\"}",
        ])
        #expect(codex.map(\.kind) == [.compaction])
    }

    @Test func userLineWithTextAndToolResultKeepsBoth() {
        let events = ClaudeInsightsParser.parse(lines: [Fixture.claudeUserTextAndResult(uuid: "u1", time: "2026-11-20T10:00:00.000Z")])
        #expect(events.map(\.kind) == [.userMessage, .toolResult(success: true)])
    }

    @Test func booleansAndNegativesAreNotTokenCounts() throws {
        let line = """
        {"type":"assistant","timestamp":"2026-11-20T10:00:00.000Z","message":{"id":"m","model":"x","usage":{"input_tokens":true,"output_tokens":-5,"cache_read_input_tokens":7,"output_tokens_details":{"thinking_tokens":true}}}}
        """
        let e = try #require(ClaudeInsightsParser.parse(lines: [line]).first)
        #expect(e.usage == TokenUsage(cacheRead: 7))
        #expect(e.reasoningReported == false)
    }

    @Test func geminiTimestampMustBeAPositiveNumber() {
        let ok = GeminiInsightsParser.parse(lines: ["{\"timestamp\":1795102412248}"])
        #expect(ok.count == 1)
        for bad in ["true", "0", "-5", "\"1795102412248\"", "null"] {
            #expect(GeminiInsightsParser.parse(lines: ["{\"timestamp\":\(bad)}"]).isEmpty, "accepted \(bad)")
        }
    }

    @Test func localFileSystemStreamsLongLinesAcrossChunks() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("insights-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("x.jsonl")
        let long = String(repeating: "a", count: 50)
        try "one\n\n\(long)\nlast-without-newline".write(to: file, atomically: true, encoding: .utf8)
        var lines: [String] = []
        try LocalInsightsFileSystem(chunkSize: 7).forEachLine(at: file) { lines.append(String(decoding: $0, as: UTF8.self)); return true }
        #expect(lines == ["one", long, "last-without-newline"])
        var first: [String] = []
        try LocalInsightsFileSystem(chunkSize: 7).forEachLine(at: file) { first.append(String(decoding: $0, as: UTF8.self)); return false }
        #expect(first == ["one"])
    }

    @Test func geminiReadsOnlyTimestampAndWorkspace() throws {
        let events = GeminiInsightsParser.parse(lines: [
            "{\"display\":\"secret words\",\"timestamp\":1795102412248,\"workspace\":\"/Users/example/g\",\"type\":\"slash_command\"}",
            "{\"display\":\"no time\"}",
            "broken",
        ])
        #expect(events.count == 1)
        let e = try #require(events.first)
        #expect(e.kind == .activity)
        #expect(e.project == "/Users/example/g")
        #expect(e.timestamp == Date(timeIntervalSince1970: 1795102412.248))
        #expect(e.usage == .zero)
    }

    @Test func scannerSkipsUnreadableFileAndKeepsTheRest() throws {
        let good = "/Users/example/.claude/projects/p1/a.jsonl"
        let bad = "/Users/example/.claude/projects/p1/b.jsonl"
        let fs = FakeInsightsFileSystem(
            files: [good: [Fixture.claudeAssistant(id: "m1", time: "2026-11-26T10:00:00+08:00")]],
            failing: [bad])
        let scanner = InsightsScanner(fileSystem: fs, home: Fixture.home, clock: { Fixture.now }, timeZone: Fixture.taipei)
        let result = try #require(scanner.scan(enabled: true))
        #expect(result.skippedFiles == 1)
        #expect(result.reports[.claude]?.usage.last30Tokens.value == 30)
    }

    @Test func scannerDropsDuplicateReplyAcrossFiles() throws {
        let line = Fixture.claudeAssistant(id: "same", time: "2026-11-26T10:00:00+08:00")
        let fs = FakeInsightsFileSystem(files: [
            "/Users/example/.claude/projects/p1/a.jsonl": [line],
            "/Users/example/.claude/projects/p1/b.jsonl": [line],
        ])
        let scanner = InsightsScanner(fileSystem: fs, home: Fixture.home, clock: { Fixture.now }, timeZone: Fixture.taipei)
        let result = try #require(scanner.scan(enabled: true))
        #expect(result.reports[.claude]?.usage.last30Tokens.value == 30)
    }
}
