import Foundation

/// Turns events into the numbers each Insights tab shows. Days follow the injected time zone.
public struct InsightsAggregator: Sendable {
    private let timeZone: TimeZone

    public init(timeZone: TimeZone = .current) { self.timeZone = timeZone }

    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = timeZone
        return c
    }

    /// 0 = Monday ... 6 = Sunday.
    private func weekday(_ date: Date, _ cal: Calendar) -> Int { (cal.component(.weekday, from: date) + 5) % 7 }

    public func report(source: InsightsSource, events: [InsightEvent], now: Date) -> InsightsReport {
        let cal = calendar
        let today = cal.startOfDay(for: now)
        func day(_ offset: Int) -> Date { cal.startOfDay(for: cal.date(byAdding: .day, value: offset, to: today)!) }
        func add(_ date: Date, _ days: Int) -> Date { cal.startOfDay(for: cal.date(byAdding: .day, value: days, to: date)!) }
        let isGemini = source == .gemini
        let last30Start = day(-29), prev30Start = day(-59), tomorrow = day(1)
        let hasEvents = !events.isEmpty

        // Per-day intensity and activity.
        var intensity: [Date: Int] = [:]
        var activeDays = Set<Date>()
        for e in events {
            let d = cal.startOfDay(for: e.timestamp)
            activeDays.insert(d)
            intensity[d, default: 0] += isGemini ? (e.kind == .activity ? 1 : 0) : e.usage.total
        }

        // Usage tab.
        let usage: UsageSection
        if isGemini {
            usage = UsageSection(last30Tokens: .notProvided, previous30Tokens: .notProvided,
                                 changePercent: .notProvided, cacheShare: .notProvided,
                                 todayTokens: .notProvided, daily: .notProvided)
        } else {
            let recent = events.filter { $0.timestamp >= last30Start && $0.timestamp < tomorrow }
            let earlier = events.filter { $0.timestamp >= prev30Start && $0.timestamp < last30Start }
            let recentTokens = recent.reduce(0) { $0 + $1.usage.total }
            let earlierTokens = earlier.reduce(0) { $0 + $1.usage.total }
            let recentUsage = recent.reduce(TokenUsage.zero) { $0 + $1.usage }
            usage = UsageSection(
                last30Tokens: hasEvents ? .value(recentTokens) : .noData,
                previous30Tokens: hasEvents ? .value(earlierTokens) : .noData,
                changePercent: earlierTokens > 0 ? .value(Double(recentTokens - earlierTokens) / Double(earlierTokens) * 100) : .noData,
                cacheShare: recentUsage.allInput > 0 ? .value(Double(recentUsage.cacheRead) / Double(recentUsage.allInput)) : .noData,
                todayTokens: hasEvents ? .value(intensity[today] ?? 0) : .noData,
                daily: .value((0..<30).map { i in
                    let d = day(i - 29)
                    return DayValue(date: d, value: intensity[d] ?? 0)
                }))
        }

        // Calendar tab.
        let window182 = day(-181)
        // Streaks compare neighbouring active days, so a stray 1970 timestamp costs nothing.
        let sortedDays = activeDays.filter { $0 <= today }.sorted()
        var longest = 0, run = 0
        var previousDay: Date?
        for d in sortedDays {
            run = (previousDay.map { add($0, 1) == d } ?? false) ? run + 1 : 1
            longest = max(longest, run)
            previousDay = d
        }
        var current = 0
        var cursor = activeDays.contains(today) ? today : day(-1)
        while activeDays.contains(cursor) {
            current += 1
            cursor = add(cursor, -1)
        }
        // 26 weeks, Monday-based, the last column holding this week.
        let thisWeekStart = day(-weekday(today, cal))
        var heat: [HeatCell] = []
        var weekTotals = [Int](repeating: 0, count: 26)
        for w in 0..<26 {
            let weekStart = add(thisWeekStart, (w - 25) * 7)
            for wd in 0..<7 {
                let d = add(weekStart, wd)
                if d > today { continue }
                let v = intensity[d] ?? 0
                heat.append(HeatCell(date: d, week: w, weekday: wd, value: v))
                weekTotals[w] += v
            }
        }
        var busiestWeek: Metric<DayValue> = .noData
        if let best = weekTotals.enumerated().max(by: { $0.element < $1.element || ($0.element == $1.element && $0.offset < $1.offset) }),
           best.element > 0 {
            busiestWeek = .value(DayValue(date: add(thisWeekStart, (best.offset - 25) * 7),
                                          value: best.element))
        }
        let calendarSection = CalendarSection(
            currentStreak: current, longestStreak: longest,
            activeDaysLast182: activeDays.filter { $0 >= window182 && $0 <= today }.count,
            intensityIsTokens: !isGemini, heatmap: heat, busiestWeek: busiestWeek)

        // Insights tab (last 30 days).
        let recent = events.filter { $0.timestamp >= last30Start && $0.timestamp < tomorrow }
        let insightsSection: InsightsSection
        if isGemini {
            insightsSection = InsightsSection(repliesPerUserMessage: .notProvided, reasoningShare: .notProvided,
                                              toolSuccessRate: .notProvided, subagentModels: .notProvided,
                                              approvals: .notProvided, compactions: .notProvided,
                                              actionsPerTurn: .notProvided, appVersions: .notProvided)
        } else {
            var mainReplies = 0, userMessages = 0, toolCalls = 0, toolOK = 0, toolFail = 0, auto = 0, manual = 0, compactions = 0
            var sub: [String: Int] = [:]
            var reportedOutput = 0, reportedReasoning = 0
            for e in recent {
                if e.reasoningReported { reportedOutput += e.usage.output; reportedReasoning += e.usage.reasoning }
                switch e.kind {
                case .reply(let side):
                    if side { sub[e.model ?? "unknown", default: 0] += 1 } else { mainReplies += 1 }
                case .userMessage: userMessages += 1
                case .toolCall: toolCalls += 1
                case .toolResult(let ok): if ok { toolOK += 1 } else { toolFail += 1 }
                case .approval(let isAuto): if isAuto { auto += 1 } else { manual += 1 }
                case .compaction: compactions += 1
                case .tokens, .activity: break
                }
            }
            var lastSeen: [String: Date] = [:]
            for e in events { if let v = e.version, (lastSeen[v] ?? .distantPast) < e.timestamp { lastSeen[v] = e.timestamp } }
            let versions = lastSeen.sorted { $0.value > $1.value || ($0.value == $1.value && $0.key < $1.key) }.map(\.key)
            let tools = toolOK + toolFail
            insightsSection = InsightsSection(
                repliesPerUserMessage: userMessages > 0 ? .value(Double(mainReplies) / Double(userMessages)) : .noData,
                reasoningShare: reportedOutput > 0 ? .value(Double(reportedReasoning) / Double(reportedOutput)) : .noData,
                toolSuccessRate: tools > 0 ? .value(Double(toolOK) / Double(tools)) : .noData,
                subagentModels: source == .claude
                    ? .value(sub.map { ModelCount(model: $0.key, count: $0.value) }
                        .sorted { $0.count > $1.count || ($0.count == $1.count && $0.model < $1.model) })
                    : .notProvided,
                approvals: source == .claude ? (auto + manual > 0 ? .value(ApprovalSplit(auto: auto, manual: manual)) : .noData) : .notProvided,
                compactions: .value(compactions),
                actionsPerTurn: userMessages > 0 ? .value(Double(toolCalls) / Double(userMessages)) : .noData,
                appVersions: versions.isEmpty ? .noData : .value(versions))
        }

        // Fun stats (all scanned data). "Reply" = a reply, or an activity entry for Gemini.
        let counted = events.filter { $0.timestamp < tomorrow && (isGemini ? $0.kind == .activity : isReply($0.kind)) }
        var hours = [Int](repeating: 0, count: 24)
        var weekdays = [Int](repeating: 0, count: 7)
        var projects: [String: Int] = [:]
        for e in counted {
            hours[cal.component(.hour, from: e.timestamp)] += 1
            weekdays[weekday(e.timestamp, cal)] += 1
            if let p = e.project { projects[p, default: 0] += 1 }
        }
        func argmax(_ a: [Int]) -> Metric<Int> {
            guard let m = a.max(), m > 0, let i = a.firstIndex(of: m) else { return .noData }
            return .value(i)
        }
        var busiestDay: Metric<DayValue> = .notProvided
        var longestReply: Metric<Int> = .notProvided
        if !isGemini {
            busiestDay = .noData
            // Ties go to the newer day, the same rule as the busiest week.
            if let best = intensity.filter({ $0.value > 0 && $0.key <= today }).max(by: { $0.value < $1.value || ($0.value == $1.value && $0.key < $1.key) }) {
                busiestDay = .value(DayValue(date: best.key, value: best.value))
            }
            let outputs = events.compactMap { e -> Int? in
                if isReply(e.kind) { return e.usage.output }
                return e.kind == .tokens ? e.requestOutput : nil
            }
            longestReply = (outputs.max() ?? 0) > 0 ? .value(outputs.max()!) : .noData
        }
        let topProject = projects.max { $0.value < $1.value || ($0.value == $1.value && $0.key > $1.key) }
        let fun = FunSection(mostActiveHour: argmax(hours), mostActiveWeekday: argmax(weekdays),
                             hourHistogram: hours, busiestDay: busiestDay, longestReplyOutputTokens: longestReply,
                             mostUsedProject: topProject.map { .value($0.key) } ?? .noData)

        return InsightsReport(source: source, generatedAt: now, usage: usage, calendar: calendarSection,
                              insights: insightsSection, fun: fun)
    }

    private func isReply(_ kind: InsightEvent.Kind) -> Bool {
        if case .reply = kind { return true }
        return false
    }
}
