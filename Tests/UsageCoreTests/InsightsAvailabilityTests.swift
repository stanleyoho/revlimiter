import Foundation
import Testing
@testable import UsageCore

@Suite struct InsightsAvailabilityTests {
    @Test func limitsProvidersMatchSupportedSources() {
        #expect(InsightsSource.claude.limitsProvider == .claude)
        #expect(InsightsSource.codex.limitsProvider == .codex)
        #expect(InsightsSource.gemini.limitsProvider == .antigravity)
    }

    private func report(_ source: InsightsSource, _ events: [InsightEvent]) -> InsightsReport {
        InsightsAggregator(timeZone: Fixture.taipei).report(source: source, events: events, now: Fixture.now)
    }

    @Test func geminiTokensAreNotProvidedRatherThanZero() {
        let r = report(.gemini, [InsightEvent(kind: .activity, timestamp: Fixture.date("2026-11-26T10:00:00+08:00"), project: "/Users/example/g")])
        #expect(r.usage.last30Tokens == .notProvided)
        #expect(r.usage.previous30Tokens == .notProvided)
        #expect(r.usage.changePercent == .notProvided)
        #expect(r.usage.cacheShare == .notProvided)
        #expect(r.usage.todayTokens == .notProvided)
        #expect(r.usage.daily == .notProvided)
        #expect(r.insights.repliesPerUserMessage == .notProvided)
        #expect(r.insights.toolSuccessRate == .notProvided)
        #expect(r.insights.compactions == .notProvided)
        #expect(r.insights.appVersions == .notProvided)
        #expect(r.fun.busiestDay == .notProvided)
        #expect(r.fun.longestReplyOutputTokens == .notProvided)
        #expect(r.usage.last30Tokens.value == nil)
    }

    @Test func codexHasNoSubagentModelsOrApprovals() {
        let r = report(.codex, [Fixture.event(.reply(isSidechain: false), "2026-11-26T10:00:00+08:00", tokens: 5)])
        #expect(r.insights.subagentModels == .notProvided)
        #expect(r.insights.approvals == .notProvided)
        #expect(r.usage.last30Tokens == .value(5))
        #expect(r.insights.compactions == .value(0))   // provided, and genuinely zero
    }

    @Test func claudeProvidesSubagentModelsAndApprovalsEvenWhenEmpty() {
        let r = report(.claude, [Fixture.event(.reply(isSidechain: false), "2026-11-26T10:00:00+08:00", tokens: 5)])
        #expect(r.insights.subagentModels == .value([]))
        #expect(r.insights.approvals == .noData)   // provided, but nothing to show: not "not provided"
        #expect(r.insights.approvals != .notProvided)
    }
}
