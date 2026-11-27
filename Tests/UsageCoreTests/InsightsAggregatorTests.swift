import Foundation
import Testing
@testable import UsageCore

@Suite struct InsightsAggregatorTests {
    private func report(_ events: [InsightEvent], source: InsightsSource = .claude,
                        timeZone: TimeZone = Fixture.taipei) -> InsightsReport {
        InsightsAggregator(timeZone: timeZone).report(source: source, events: events, now: Fixture.now)
    }

    private func reply(_ time: String, tokens: Int = 0, output: Int = 0, reasoning: Int = 0,
                       project: String? = nil, sidechain: Bool = false, model: String? = nil,
                       version: String? = nil) -> InsightEvent {
        Fixture.event(.reply(isSidechain: sidechain), time, tokens: tokens, output: output,
                      reasoning: reasoning, model: model, project: project, version: version)
    }

    @Test func thirtyDayTotalsAndPercentChange() {
        let r = report([
            reply("2026-11-27T09:00:00+08:00", tokens: 100),   // today
            reply("2026-11-01T10:00:00+08:00", tokens: 300),   // last 30 days
            reply("2026-10-20T10:00:00+08:00", tokens: 200),   // the 30 days before
            reply("2026-08-01T10:00:00+08:00", tokens: 999),   // older, counted in neither
        ])
        #expect(r.usage.last30Tokens == .value(400))
        #expect(r.usage.previous30Tokens == .value(200))
        #expect(r.usage.changePercent == .value(100))
        #expect(r.usage.todayTokens == .value(100))
        let daily = r.usage.daily.value ?? []
        #expect(daily.count == 30)
        #expect(daily.last == DayValue(date: Fixture.date("2026-11-27T00:00:00+08:00"), value: 100))
        #expect(daily.first?.date == Fixture.date("2026-10-29T00:00:00+08:00"))
    }

    @Test func percentChangeHasNoDataWhenEarlierPeriodIsEmpty() {
        let r = report([reply("2026-11-26T10:00:00+08:00", tokens: 50)])
        #expect(r.usage.previous30Tokens == .value(0))
        #expect(r.usage.changePercent == .noData)
    }

    @Test func cacheShareIsCachedPartOfAllInput() {
        let e = InsightEvent(kind: .reply(isSidechain: false), timestamp: Fixture.date("2026-11-26T10:00:00+08:00"),
                             usage: TokenUsage(input: 20, cacheRead: 60, cacheWrite: 20, output: 5))
        #expect(report([e]).usage.cacheShare == .value(0.6))
    }

    @Test func streaksAcrossGapAndMidnight() {
        var events = (10...14).map { reply("2026-11-\($0)T12:00:00+08:00", tokens: 1) }
        // 23:30 and 00:30 Taipei are the same UTC day but two different local days.
        events += [reply("2026-11-24T23:30:00+08:00", tokens: 1), reply("2026-11-25T00:30:00+08:00", tokens: 1),
                   reply("2026-11-26T12:00:00+08:00", tokens: 1), reply("2026-11-27T09:00:00+08:00", tokens: 1)]
        let r = report(events)
        #expect(r.calendar.currentStreak == 4)      // 24, 25, 26, 27
        #expect(r.calendar.longestStreak == 5)      // 10...14
        #expect(r.calendar.activeDaysLast182 == 9)
        // Same events in UTC: the midnight pair collapses into one day (the 24th) and the 25th is empty.
        let utc = report(events, timeZone: TimeZone(identifier: "UTC")!)
        #expect(utc.calendar.currentStreak == 2)   // 26, 27
    }

    @Test func currentStreakCountsFromYesterdayWhenTodayIsEmpty() {
        let r = report([reply("2026-11-25T12:00:00+08:00", tokens: 1), reply("2026-11-26T12:00:00+08:00", tokens: 1)])
        #expect(r.calendar.currentStreak == 2)
        #expect(report([reply("2026-11-20T12:00:00+08:00", tokens: 1)]).calendar.currentStreak == 0)
    }

    @Test func heatmapBucketsAndBusiestWeek() {
        let r = report([
            reply("2026-11-27T09:00:00+08:00", tokens: 50),   // Friday, this week
            reply("2026-11-23T09:00:00+08:00", tokens: 70),   // Monday, this week
            reply("2026-11-16T09:00:00+08:00", tokens: 500),  // Monday, last week
        ])
        let cells = r.calendar.heatmap
        #expect(cells.count == 25 * 7 + 5)   // 25 full weeks plus Mon-Fri of this one
        func cell(_ day: String) -> HeatCell? { cells.first { $0.date == Fixture.date("\(day)T00:00:00+08:00") } }
        #expect(cell("2026-11-27").map { [$0.week, $0.weekday, $0.value] } == [25, 4, 50])
        #expect(cell("2026-11-23").map { [$0.week, $0.weekday, $0.value] } == [25, 0, 70])
        #expect(cell("2026-11-16").map { [$0.week, $0.weekday, $0.value] } == [24, 0, 500])
        #expect(cell("2026-11-28") == nil)   // future
        #expect(r.calendar.busiestWeek == .value(DayValue(date: Fixture.date("2026-11-16T00:00:00+08:00"), value: 500)))
        #expect(r.calendar.intensityIsTokens)
    }

    @Test func busiestDayHourHistogramAndTopProject() {
        let r = report([
            reply("2026-11-27T09:10:00+08:00", tokens: 10, project: "/Users/example/a"),
            reply("2026-11-27T09:40:00+08:00", tokens: 10, project: "/Users/example/a"),
            reply("2026-11-26T09:05:00+08:00", tokens: 10, project: "/Users/example/b"),
            reply("2026-11-16T22:00:00+08:00", tokens: 900, output: 800, project: "/Users/example/b"),
        ])
        #expect(r.fun.hourHistogram.count == 24)
        #expect(r.fun.hourHistogram[9] == 3)
        #expect(r.fun.hourHistogram[22] == 1)
        #expect(r.fun.mostActiveHour == .value(9))
        #expect(r.fun.mostActiveWeekday == .value(4))   // Friday: 2 replies on the 27th beats Mon/Thu with 1
        #expect(r.fun.busiestDay == .value(DayValue(date: Fixture.date("2026-11-16T00:00:00+08:00"), value: 1700)))
        #expect(r.fun.longestReplyOutputTokens == .value(800))
        #expect(r.fun.mostUsedProject == .value("/Users/example/a"))   // a: 2, b: 2 -> tie broken by name
    }

    @Test func toolSuccessRateAndRepliesPerUserMessage() {
        let t = "2026-11-26T10:00:00+08:00"
        let r = report([
            Fixture.event(.userMessage, t), Fixture.event(.userMessage, t), Fixture.event(.userMessage, t),
            reply(t, output: 60, reasoning: 15), reply(t, output: 40, reasoning: 10),
            reply(t), reply(t), reply(t), reply(t),
            reply(t, sidechain: true, model: "claude-sub"),
            Fixture.event(.toolResult(success: true), t), Fixture.event(.toolResult(success: true), t),
            Fixture.event(.toolResult(success: true), t), Fixture.event(.toolResult(success: false), t),
            // Six calls were made; two never got a result. Success rate uses results, actions use calls.
            Fixture.event(.toolCall, t), Fixture.event(.toolCall, t), Fixture.event(.toolCall, t),
            Fixture.event(.toolCall, t), Fixture.event(.toolCall, t), Fixture.event(.toolCall, t),
            Fixture.event(.compaction, t),
        ])
        #expect(r.insights.toolSuccessRate == .value(0.75))
        #expect(r.insights.repliesPerUserMessage == .value(2))   // 6 main replies / 3 messages; sidechain excluded
        #expect(r.insights.reasoningShare == .value(0.25))
        #expect(r.insights.actionsPerTurn == .value(2))   // 6 calls / 3 messages
        #expect(r.insights.compactions == .value(1))
        #expect(r.insights.subagentModels == .value([ModelCount(model: "claude-sub", count: 1)]))
    }

    @Test func approvalsAndVersions() {
        let r = report([
            Fixture.event(.approval(auto: true), "2026-11-26T10:00:00+08:00"),
            Fixture.event(.approval(auto: true), "2026-11-26T10:01:00+08:00"),
            Fixture.event(.approval(auto: false), "2026-11-26T10:02:00+08:00"),
            reply("2026-11-20T10:00:00+08:00", version: "1.0.0"),
            reply("2026-11-26T10:00:00+08:00", version: "1.1.0"),
        ])
        #expect(r.insights.approvals == .value(ApprovalSplit(auto: 2, manual: 1)))
        #expect(r.insights.appVersions == .value(["1.1.0", "1.0.0"]))
    }

    @Test func geminiCountsActivityForCalendarAndFun() {
        let a = { (t: String, p: String) in InsightEvent(kind: .activity, timestamp: Fixture.date(t), project: p) }
        let r = report([a("2026-11-27T20:00:00+08:00", "/Users/example/g1"), a("2026-11-27T20:30:00+08:00", "/Users/example/g1"),
                        a("2026-11-26T08:00:00+08:00", "/Users/example/g2")], source: .gemini)
        #expect(r.calendar.intensityIsTokens == false)
        #expect(r.calendar.heatmap.first { $0.date == Fixture.date("2026-11-27T00:00:00+08:00") }?.value == 2)
        #expect(r.calendar.currentStreak == 2)
        #expect(r.fun.mostActiveHour == .value(20))
        #expect(r.fun.mostActiveWeekday == .value(4))
        #expect(r.fun.mostUsedProject == .value("/Users/example/g1"))
    }

    @Test func streakIgnoresStrayEpochTimestampAndFutureDays() {
        let r = report([reply("1970-01-01T00:00:00Z", tokens: 1), reply("2026-11-26T12:00:00+08:00", tokens: 1),
                        reply("2026-11-27T09:00:00+08:00", tokens: 1), reply("2026-12-30T09:00:00+08:00", tokens: 1)])
        #expect(r.calendar.currentStreak == 2)
        #expect(r.calendar.longestStreak == 2)
        #expect(r.calendar.activeDaysLast182 == 2)
    }

    @Test func streakSurvivesMidnightDaylightSavingChange() {
        // Santiago skips local midnight on 2026-09-06 (clocks jump 00:00 -> 01:00).
        let tz = TimeZone(identifier: "America/Santiago")!
        let events = ["2026-09-04", "2026-09-05", "2026-09-06", "2026-09-07", "2026-09-08"].map {
            reply("\($0)T12:00:00-03:00", tokens: 1)
        }
        let now = Fixture.date("2026-09-08T14:00:00-03:00")
        let r = InsightsAggregator(timeZone: tz).report(source: .claude, events: events, now: now)
        #expect(r.calendar.currentStreak == 5)
        #expect(r.calendar.longestStreak == 5)
        #expect(r.usage.daily.value?.count == 30)
        #expect(r.calendar.heatmap.allSatisfy { $0.value >= 0 })
        #expect(r.calendar.heatmap.filter { $0.value > 0 }.count == 5)
    }

    @Test func codexLongestReplyUsesPerRequestOutput() {
        var a = Fixture.event(.tokens, "2026-11-26T10:00:00+08:00", output: 900)
        a.requestOutput = 120
        var b = Fixture.event(.tokens, "2026-11-26T11:00:00+08:00", output: 500)
        b.requestOutput = 300
        #expect(report([a, b], source: .codex).fun.longestReplyOutputTokens == .value(300))
    }

    @Test func reasoningShareIgnoresRepliesThatDoNotReportIt() throws {
        // Only a thinking duration, no output_tokens_details: no reasoning figure at all.
        let none = ClaudeInsightsParser.parse(lines: [
            Fixture.claudeAssistant(id: "a", time: "2026-11-26T10:00:00+08:00", output: 100, details: false),
        ])
        #expect(report(none).insights.reasoningShare == .noData)
        // One reply reports 25 of 100; the other reports nothing and must not enter the denominator.
        let mixed = ClaudeInsightsParser.parse(lines: [
            Fixture.claudeAssistant(id: "b", time: "2026-11-26T10:00:00+08:00", output: 100, thinking: 25),
            Fixture.claudeAssistant(id: "c", time: "2026-11-26T10:01:00+08:00", output: 900, details: false),
        ])
        #expect(report(mixed).insights.reasoningShare == .value(0.25))
    }

    @Test func funStatsIgnoreFutureTimestampsAndTieGoesToNewerDay() {
        let r = report([
            reply("2026-11-27T09:00:00+08:00", tokens: 100),
            reply("2026-11-25T09:00:00+08:00", tokens: 100),   // same intensity, older
            reply("2026-12-20T03:00:00+08:00", tokens: 100_000),   // in the future
        ])
        #expect(r.fun.hourHistogram[3] == 0)
        #expect(r.fun.busiestDay == .value(DayValue(date: Fixture.date("2026-11-27T00:00:00+08:00"), value: 100)))
        // Mon 23 .. Fri 27 holds both days of the week, so the week total wins; ties elsewhere pick newer.
        #expect(r.calendar.busiestWeek == .value(DayValue(date: Fixture.date("2026-11-23T00:00:00+08:00"), value: 200)))
    }

    @Test func emptyInputGivesNoDataNotCrash() {
        let r = report([])
        #expect(r.usage.last30Tokens == .noData)
        #expect(r.calendar.currentStreak == 0)
        #expect(r.fun.mostActiveHour == .noData)
        #expect(r.fun.hourHistogram == Array(repeating: 0, count: 24))
    }
}
