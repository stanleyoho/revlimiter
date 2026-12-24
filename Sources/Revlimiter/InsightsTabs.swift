import Charts
import SwiftUI
import UsageCore

struct UsageTab: View {
    let report: InsightsReport
    let model: AppModel

    var body: some View {
        let u = report.usage, s = report.source
        CardGrid {
            StatCard(L("Last 30 days"), u.last30Tokens, source: s, detail: L("tokens"), format: InsightsFormat.tokens)
            StatCard(L("vs previous 30 days"), u.changePercent, source: s, detail: previousText(u),
                     format: InsightsFormat.signedPercent)
            StatCard(L("Cache share of input"), u.cacheShare, source: s, format: InsightsFormat.percent)
            StatCard(L("Today"), u.todayTokens, source: s, detail: L("tokens"), format: InsightsFormat.tokens)
        }
        SectionTitle(L("Tokens per day, last 30 days"))
        if let daily = u.daily.value {
            Chart(daily, id: \.date) { point in
                BarMark(x: .value("Day", point.date, unit: .day), y: .value("Tokens", point.value))
                    .foregroundStyle(s.dotColor.gradient)
                    .cornerRadius(2)
            }
            .chartYAxis { AxisMarks { v in AxisGridLine(); AxisValueLabel { if let n = v.as(Int.self) { Text(verbatim: InsightsFormat.tokens(n)) } } } }
            .frame(height: 180)
        } else {
            NotProvidedNote(source: s)
        }
        if let provider = s.limitsProvider, provider != .claude || model.settings.claudeUsageEnabled {
            SectionTitle(L("Limits"))
            LimitsBlock(provider: provider, model: model)
        }
    }

    private func previousText(_ u: UsageSection) -> String? {
        u.previous30Tokens.value.map { LF("previous: %@", InsightsFormat.tokens($0)) }
    }
}

/// The 5-hour and weekly bars come from the snapshot the app already polls.
private struct LimitsBlock: View {
    let provider: ProviderID
    let model: AppModel

    var body: some View {
        // Countdowns refresh every 30 s while the tab is visible.
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let general = model.store.states[provider]?.snapshot
                .map { DisplayModel.splitByModel($0.limits).general } ?? []
            if general.isEmpty {
                Text(L("No limit data yet")).font(.callout).foregroundStyle(.secondary)
            } else {
                VStack(spacing: 8) {
                    ForEach(general, id: \.id) { limit in
                        LimitRowView(limit: limit, now: context.date, warn: model.settings.warnThreshold,
                                     critical: model.settings.criticalThreshold)
                    }
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.secondary.opacity(0.08)))
            }
        }
    }
}

struct CalendarTab: View {
    let report: InsightsReport

    var body: some View {
        let c = report.calendar, s = report.source
        CardGrid {
            StatCard(L("Current streak"), LF("%lld days", c.currentStreak))
            StatCard(L("Longest streak"), LF("%lld days", c.longestStreak))
            StatCard(L("Active days"), "\(c.activeDaysLast182)", detail: L("of the last 182 days"))
            StatCard(L("Busiest week"), c.busiestWeek, source: s,
                     detail: c.busiestWeek.value.map { LF("week of %@", InsightsFormat.day($0.date)) },
                     format: { c.intensityIsTokens ? InsightsFormat.tokens($0.value) : LF("%lld entries", $0.value) })
        }
        SectionTitle(L("Last 26 weeks"))
        Heatmap(cells: c.heatmap, tint: s.dotColor)
        Text(c.intensityIsTokens ? L("Darker means more tokens that day.") : L("Darker means more activity that day."))
            .font(.caption).foregroundStyle(.secondary)
    }
}

private struct Heatmap: View {
    let cells: [HeatCell]
    let tint: Color

    var body: some View {
        let peak = max(cells.map(\.value).max() ?? 0, 1)
        let lookup = Dictionary(uniqueKeysWithValues: cells.map { ("\($0.week)-\($0.weekday)", $0) })
        HStack(alignment: .top, spacing: 3) {
            VStack(spacing: 3) {
                ForEach(0..<7, id: \.self) { wd in
                    Text(verbatim: wd % 2 == 0 ? Calendar.current.shortWeekdaySymbols[(wd + 1) % 7] : "")
                        .font(.system(size: 9)).foregroundStyle(.secondary)
                        .frame(width: 28, height: 14, alignment: .trailing)
                }
            }
            ForEach(0..<26, id: \.self) { week in
                VStack(spacing: 3) {
                    ForEach(0..<7, id: \.self) { wd in
                        if let cell = lookup["\(week)-\(wd)"] {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(cell.value == 0 ? Color.primary.opacity(0.08)
                                      : tint.opacity(0.25 + 0.75 * Double(cell.value) / Double(peak)))
                                .frame(width: 14, height: 14)
                                .help("\(InsightsFormat.day(cell.date)): \(cell.value)")
                        } else {
                            Color.clear.frame(width: 14, height: 14)
                        }
                    }
                }
            }
        }
    }
}

struct InsightsTabView: View {
    let report: InsightsReport

    var body: some View {
        let i = report.insights, s = report.source
        CardGrid {
            StatCard(L("Replies per message"), i.repliesPerUserMessage, source: s, detail: L("last 30 days"),
                     format: InsightsFormat.decimal)
            StatCard(L("Reasoning share of output"), i.reasoningShare, source: s, detail: L("last 30 days"),
                     format: InsightsFormat.percent)
            StatCard(L("Tool success rate"), i.toolSuccessRate, source: s, detail: L("last 30 days"),
                     format: InsightsFormat.percent)
            StatCard(L("Actions per turn"), i.actionsPerTurn, source: s, detail: L("last 30 days"),
                     format: InsightsFormat.decimal)
            StatCard(L("Compactions"), i.compactions, source: s, detail: L("last 30 days"), format: { "\($0)" })
        }
        SectionTitle(L("Subagent models"))
        switch i.subagentModels {
        case .value(let models) where !models.isEmpty:
            let peak = models.map(\.count).max() ?? 1
            ForEach(models, id: \.model) { HBarRow(label: $0.model, value: $0.count, maxValue: peak, tint: s.dotColor) }
        case .value, .noData: Text(L("None in the last 30 days")).font(.callout).foregroundStyle(.secondary)
        case .notProvided: NotProvidedNote(source: s)
        }
        SectionTitle(L("Auto-approved vs manual"))
        switch i.approvals {
        case .value(let split):
            let peak = max(split.auto, split.manual, 1)
            HBarRow(label: L("Auto-approved"), value: split.auto, maxValue: peak, tint: s.dotColor)
            HBarRow(label: L("Manual"), value: split.manual, maxValue: peak, tint: .secondary)
        case .noData: Text(L("None in the last 30 days")).font(.callout).foregroundStyle(.secondary)
        case .notProvided: NotProvidedNote(source: s)
        }
        SectionTitle(L("App versions seen"))
        switch i.appVersions {
        case .value(let versions): Text(verbatim: versions.joined(separator: "  ·  ")).font(.callout.monospaced())
        case .noData: Text("–").foregroundStyle(.secondary)
        case .notProvided: NotProvidedNote(source: s)
        }
    }
}

struct FunTab: View {
    let report: InsightsReport

    var body: some View {
        let f = report.fun, s = report.source
        CardGrid {
            StatCard(L("Most active hour"), f.mostActiveHour, source: s, format: InsightsFormat.hour)
            StatCard(L("Most active weekday"), f.mostActiveWeekday, source: s, format: InsightsFormat.weekday)
            StatCard(L("Busiest day"), f.busiestDay, source: s,
                     detail: f.busiestDay.value.map { InsightsFormat.day($0.date) },
                     format: { InsightsFormat.tokens($0.value) })
            StatCard(L("Longest single reply"), f.longestReplyOutputTokens, source: s, detail: L("output tokens"),
                     format: InsightsFormat.tokens)
            StatCard(L("Most-used project"), f.mostUsedProject, source: s, format: InsightsFormat.project)
        }
        SectionTitle(s == .gemini ? L("Activity by hour") : L("Replies by hour"))
        Chart(0..<24, id: \.self) { hour in
            BarMark(x: .value("Hour", hour), y: .value("Count", f.hourHistogram[hour]))
                .foregroundStyle(s.dotColor.gradient)
                .cornerRadius(2)
        }
        .chartXScale(domain: -0.5...23.5)
        .chartXAxis { AxisMarks(values: [0, 6, 12, 18, 23]) { v in AxisGridLine(); AxisValueLabel { if let h = v.as(Int.self) { Text(verbatim: "\(h)") } } } }
        .frame(height: 180)
    }
}
