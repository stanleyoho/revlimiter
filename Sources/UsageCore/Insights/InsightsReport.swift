import Foundation

public struct DayValue: Equatable, Sendable {
    public var date: Date
    public var value: Int
    public init(date: Date, value: Int) { self.date = date; self.value = value }
}

/// One square of the 26-week heatmap. `week` 0 is the oldest week; `weekday` 0 is Monday.
public struct HeatCell: Equatable, Sendable {
    public var date: Date
    public var week: Int
    public var weekday: Int
    public var value: Int
    public init(date: Date, week: Int, weekday: Int, value: Int) {
        self.date = date; self.week = week; self.weekday = weekday; self.value = value
    }
}

public struct ModelCount: Equatable, Sendable {
    public var model: String
    public var count: Int
    public init(model: String, count: Int) { self.model = model; self.count = count }
}

public struct ApprovalSplit: Equatable, Sendable {
    public var auto: Int
    public var manual: Int
    public init(auto: Int, manual: Int) { self.auto = auto; self.manual = manual }
}

public struct UsageSection: Equatable, Sendable {
    public var last30Tokens: Metric<Int>
    public var previous30Tokens: Metric<Int>
    /// Percent change of the last 30 days against the 30 days before (`noData` when the earlier period is 0).
    public var changePercent: Metric<Double>
    /// Cached share of input, 0...1.
    public var cacheShare: Metric<Double>
    public var todayTokens: Metric<Int>
    /// Oldest first, 30 entries ending today.
    public var daily: Metric<[DayValue]>
}

public struct CalendarSection: Equatable, Sendable {
    public var currentStreak: Int
    public var longestStreak: Int
    public var activeDaysLast182: Int
    /// True when cell values are tokens; false when they are activity counts (Gemini).
    public var intensityIsTokens: Bool
    public var heatmap: [HeatCell]
    /// Start (Monday) of the busiest week inside the heatmap window and its intensity.
    public var busiestWeek: Metric<DayValue>
}

public struct InsightsSection: Equatable, Sendable {
    public var repliesPerUserMessage: Metric<Double>
    public var reasoningShare: Metric<Double>
    public var toolSuccessRate: Metric<Double>
    public var subagentModels: Metric<[ModelCount]>
    public var approvals: Metric<ApprovalSplit>
    public var compactions: Metric<Int>
    public var actionsPerTurn: Metric<Double>
    /// Most recently seen first.
    public var appVersions: Metric<[String]>
}

public struct FunSection: Equatable, Sendable {
    public var mostActiveHour: Metric<Int>
    /// 0 = Monday.
    public var mostActiveWeekday: Metric<Int>
    /// Replies (or activity entries) per hour of day; always 24 entries.
    public var hourHistogram: [Int]
    public var busiestDay: Metric<DayValue>
    public var longestReplyOutputTokens: Metric<Int>
    public var mostUsedProject: Metric<String>
}

public struct InsightsReport: Equatable, Sendable {
    public var source: InsightsSource
    public var generatedAt: Date
    public var usage: UsageSection
    public var calendar: CalendarSection
    public var insights: InsightsSection
    public var fun: FunSection
}
