import Foundation
import Testing
@testable import UsageCore

@Suite struct InsightsPrivacyTests {
    private static let files = [
        "/Users/example/.claude/projects/p1/a.jsonl": [Fixture.claudeAssistant(id: "m1", time: "2026-11-26T10:00:00+08:00")],
        "/Users/example/.codex/sessions/2026/11/26/rollout-x.jsonl": [Fixture.codexItem("UserMessage", time: "2026-11-26T10:00:00Z")],
        "/Users/example/.gemini/antigravity-cli/history.jsonl": ["{\"timestamp\":1795102412248,\"workspace\":\"/Users/example/g\"}"],
    ]

    @Test func settingDefaultsToOffOnFreshDefaults() throws {
        let suite = "insights-test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(InsightsPreference.isEnabled(defaults) == false)
        InsightsPreference.set(true, in: defaults)
        #expect(InsightsPreference.isEnabled(defaults) == true)
        #expect(InsightsPreference.key == "insightsEnabled")
    }

    @Test func disabledScannerNeverTouchesTheFileSystem() {
        let fs = FakeInsightsFileSystem(files: Self.files)
        let scanner = InsightsScanner(fileSystem: fs, home: Fixture.home, clock: { Fixture.now }, timeZone: Fixture.taipei)
        let result = scanner.scan(enabled: InsightsPreference.isEnabled(UserDefaults(suiteName: "insights-never-\(UUID().uuidString)")!))
        #expect(result == nil)
        #expect(fs.listCalls == 0)
        #expect(fs.readCalls == 0)
    }

    @Test func turningTheSettingOffDuringTheFirstListingStopsAllFileAccess() {
        let fs = FakeInsightsFileSystem(files: Self.files)
        let enabled = Flag(true)
        fs.onList = { enabled.value = false }   // the user flips the switch while the scan is listing
        let scanner = InsightsScanner(fileSystem: fs, home: Fixture.home, clock: { Fixture.now }, timeZone: Fixture.taipei)
        let result = scanner.scan(enabled: true, isCancelled: { !enabled.value })
        #expect(result == nil)
        #expect(fs.listCalls == 1)
        #expect(fs.readCalls == 0)
    }

    @Test func cancellationBetweenLinesStopsReading() {
        let many = (0..<2000).map { Fixture.claudeAssistant(id: "m\($0)", time: "2026-11-26T10:00:00+08:00") }
        let fs = FakeInsightsFileSystem(files: ["/Users/example/.claude/projects/p1/a.jsonl": many,
                                                "/Users/example/.claude/projects/p1/b.jsonl": many])
        let calls = Flag(false)
        let scanner = InsightsScanner(fileSystem: fs, home: Fixture.home, clock: { Fixture.now }, timeZone: Fixture.taipei)
        // Cancel once the first file has been opened.
        let result = scanner.scan(enabled: true, isCancelled: { fs.readCalls >= 1 && { calls.value = true; return true }() })
        #expect(result == nil)
        #expect(calls.value)
        #expect(fs.readCalls == 1)
    }

    @Test func symlinkedDirectoriesAreNotWalked() throws {
        let fs = FakeInsightsFileSystem(
            files: [
                "/Users/example/.claude/projects/real/a.jsonl": [Fixture.claudeAssistant(id: "ok", time: "2026-11-26T10:00:00+08:00")],
                "/Users/example/.claude/projects/loop/b.jsonl": [Fixture.claudeAssistant(id: "bad", time: "2026-11-26T10:00:00+08:00")],
                "/Users/example/.codex/sessions/2026/rollout-a.jsonl": [Fixture.codexItem("UserMessage", time: "2026-11-26T10:00:00Z")],
                "/Users/example/.codex/sessions/link/rollout-b.jsonl": [Fixture.codexItem("UserMessage", time: "2026-11-26T10:00:00Z")],
            ],
            symlinks: ["/Users/example/.claude/projects/loop", "/Users/example/.codex/sessions/link"])
        let scanner = InsightsScanner(fileSystem: fs, home: Fixture.home, clock: { Fixture.now }, timeZone: Fixture.taipei)
        let result = try #require(scanner.scan(enabled: true))
        #expect(result.reports[.claude]?.usage.last30Tokens.value == 30)   // only "ok" (10 + 20 tokens)
        #expect(fs.readCalls == 2)   // real claude file and real codex file; no Gemini history exists
    }

    @Test func symlinkedAndNonRegularFilesAreNeverRead() throws {
        let real = "/Users/example/.claude/projects/p/real.jsonl"
        let realCodex = "/Users/example/.codex/sessions/2026/rollout-real.jsonl"
        let fs = FakeInsightsFileSystem(
            files: [
                real: [Fixture.claudeAssistant(id: "ok", time: "2026-11-26T10:00:00+08:00")],
                "/Users/example/.claude/projects/p/link.jsonl": [Fixture.claudeAssistant(id: "bad", time: "2026-11-26T10:00:00+08:00")],
                realCodex: [Fixture.codexItem("UserMessage", time: "2026-11-26T10:00:00Z")],
                "/Users/example/.codex/sessions/2026/rollout-link.jsonl": [Fixture.codexItem("UserMessage", time: "2026-11-26T10:00:00Z")],
                "/Users/example/.gemini/antigravity-cli/history.jsonl": ["{\"timestamp\":1795102412248,\"workspace\":\"/Users/example/g\"}"],
            ],
            symlinks: ["/Users/example/.claude/projects/p/link.jsonl",
                       "/Users/example/.codex/sessions/2026/rollout-link.jsonl",
                       "/Users/example/.gemini/antigravity-cli/history.jsonl"])
        let scanner = InsightsScanner(fileSystem: fs, home: Fixture.home, clock: { Fixture.now }, timeZone: Fixture.taipei)
        let result = try #require(scanner.scan(enabled: true))
        #expect(fs.readPaths.sorted() == [realCodex, real].sorted())
        #expect(result.reports[.gemini]?.fun.mostUsedProject == .noData)   // linked history was not read
    }

    @Test func geminiFileThatFailsHalfWayContributesNothing() throws {
        let path = "/Users/example/.gemini/antigravity-cli/history.jsonl"
        let fs = FakeInsightsFileSystem(
            files: [path: ["{\"timestamp\":1795102412248,\"workspace\":\"/Users/example/g\"}",
                           "{\"timestamp\":1795102412249,\"workspace\":\"/Users/example/g\"}"]],
            failAfterFirstLine: [path])
        let scanner = InsightsScanner(fileSystem: fs, home: Fixture.home, clock: { Fixture.now }, timeZone: Fixture.taipei)
        let result = try #require(scanner.scan(enabled: true))
        #expect(fs.readCalls == 1)
        #expect(result.skippedFiles == 1)
        #expect(result.reports[.gemini]?.fun.mostUsedProject == .noData)
        #expect(result.reports[.gemini]?.calendar.activeDaysLast182 == 0)
    }

    @Test func enabledScannerReadsTheThreeFolders() throws {
        let fs = FakeInsightsFileSystem(files: Self.files)
        let scanner = InsightsScanner(fileSystem: fs, home: Fixture.home, clock: { Fixture.now }, timeZone: Fixture.taipei)
        let result = try #require(scanner.scan(enabled: true))
        #expect(fs.readCalls == 3)
        #expect(Set(result.reports.keys) == Set(InsightsSource.allCases))
    }
}

final class Flag: @unchecked Sendable {
    private let lock = NSLock()
    private var _value: Bool
    init(_ value: Bool) { _value = value }
    var value: Bool {
        get { lock.withLock { _value } }
        set { lock.withLock { _value = newValue } }
    }
}
