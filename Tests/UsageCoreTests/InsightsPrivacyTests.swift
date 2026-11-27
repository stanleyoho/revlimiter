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

    @Test func enabledScannerReadsTheThreeFolders() throws {
        let fs = FakeInsightsFileSystem(files: Self.files)
        let scanner = InsightsScanner(fileSystem: fs, home: Fixture.home, clock: { Fixture.now }, timeZone: Fixture.taipei)
        let result = try #require(scanner.scan(enabled: true))
        #expect(fs.readCalls == 3)
        #expect(Set(result.reports.keys) == Set(InsightsSource.allCases))
    }
}
