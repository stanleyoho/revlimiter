import Charts
import SwiftUI
import UsageCore

struct InsightsView: View {
    let model: AppModel

    var body: some View {
        Group {
            if model.settings.insightsEnabled {
                InsightsContent(model: model, insights: model.insights)
            } else {
                InsightsOptInView(settings: model.settings)
            }
        }
        .frame(minWidth: 560, minHeight: 520)
    }
}

/// Shown until the user turns Insights on. Nothing under the three log folders has been touched yet.
struct InsightsOptInView: View {
    @Bindable var settings: AppSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("Insights is off")).font(.title2.bold())
            Text(L("Insights shows your usage history and habits for Claude Code, Codex and Gemini (Antigravity). To do that, Revlimiter reads these folders:"))
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: "~/.claude/projects").font(.callout.monospaced())
                Text(verbatim: "~/.codex/sessions").font(.callout.monospaced())
                Text(verbatim: "~/.gemini/antigravity-cli").font(.callout.monospaced())
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.1)))
            Label(L("Everything is computed on this Mac. Nothing is uploaded."), systemImage: "lock")
            Label(L("Only times, token counts, model names, tool results and project folders are read. Conversation text is never stored."), systemImage: "text.badge.xmark")
            Label(L("Results stay in memory and are never written to disk."), systemImage: "memorychip")
            Text(L("You can turn this off any time in Settings.")).font(.callout).foregroundStyle(.secondary)
            Button(L("Enable")) { settings.insightsEnabled = true }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct InsightsContent: View {
    let model: AppModel
    @Bindable var insights: InsightsModel

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                Picker("", selection: $insights.source) {
                    ForEach(InsightsSource.allCases, id: \.self) { source in
                        Text(verbatim: source.providerID.displayName).tag(source)
                    }
                }
                .pickerStyle(.segmented).labelsHidden()
                Picker("", selection: $insights.tab) {
                    ForEach(InsightsTab.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden()
            }
            .padding(14)
            Divider()
            if let report = insights.result?.reports[insights.source] {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        switch insights.tab {
                        case .usage: UsageTab(report: report, model: model)
                        case .calendar: CalendarTab(report: report)
                        case .insights: InsightsTabView(report: report)
                        case .fun: FunTab(report: report)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                VStack(spacing: 10) {
                    ProgressView()
                    Text(L("Calculating…")).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

// MARK: - Building blocks

enum InsightsFormat {
    static func tokens(_ n: Int) -> String { n.formatted(.number.notation(.compactName).precision(.fractionLength(0...1))) }
    static func percent(_ fraction: Double) -> String { "\(Int((fraction * 100).rounded()))%" }
    static func decimal(_ x: Double) -> String { x.formatted(.number.precision(.fractionLength(0...1))) }
    static func signedPercent(_ p: Double) -> String {
        let r = Int(p.rounded())
        return (r > 0 ? "+" : "") + "\(r)%"
    }
    static func day(_ date: Date) -> String { date.formatted(.dateTime.month(.abbreviated).day()) }
    static func hour(_ h: Int) -> String { String(format: "%02d:00", h) }
    static func weekday(_ index: Int) -> String {
        let symbols = Calendar.current.weekdaySymbols   // Sunday first
        return symbols[(index + 1) % 7]
    }
    static func project(_ path: String) -> String { (path as NSString).lastPathComponent }
}

/// A rounded card: big number, small caption. Handles the "not provided" case in one place.
struct StatCard: View {
    let caption: String
    let text: String?
    var detail: String? = nil
    var notProvidedBy: String? = nil

    init(_ caption: String, _ text: String, detail: String? = nil) {
        self.caption = caption; self.text = text; self.detail = detail
    }

    init<V>(_ caption: String, _ metric: Metric<V>, source: InsightsSource, detail: String? = nil,
            format: (V) -> String) {
        self.caption = caption
        self.detail = detail
        switch metric {
        case .value(let v): text = format(v)
        case .noData: text = "–"
        case .notProvided: text = nil; notProvidedBy = source.providerID.displayName
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let text {
                Text(verbatim: text).font(.system(size: 26, weight: .semibold, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.5)
            } else {
                Text(verbatim: "—").font(.system(size: 26, weight: .semibold, design: .rounded)).foregroundStyle(.tertiary)
            }
            Text(caption).font(.caption).foregroundStyle(.secondary)
            if let notProvidedBy {
                Text(LF("Not provided by %@", notProvidedBy)).font(.caption2).foregroundStyle(.tertiary)
            } else if let detail {
                Text(verbatim: detail).font(.caption2).foregroundStyle(.tertiary).lineLimit(1)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 84, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.secondary.opacity(0.10)))
    }
}

struct CardGrid<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) { content }
    }
}

struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.headline) }
}

/// A labelled horizontal bar: label, bar scaled to `maxValue`, value text.
struct HBarRow: View {
    let label: String
    let value: Int
    let maxValue: Int
    let tint: Color

    var body: some View {
        HStack(spacing: 8) {
            Text(verbatim: label).font(.caption).frame(width: 150, alignment: .leading).lineLimit(1)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.1))
                    Capsule().fill(tint).frame(width: geo.size.width * CGFloat(value) / CGFloat(max(maxValue, 1)))
                }
            }
            .frame(height: 8)
            Text(verbatim: "\(value)").font(.caption.monospacedDigit()).frame(width: 56, alignment: .trailing)
        }
    }
}

struct NotProvidedNote: View {
    let source: InsightsSource
    var body: some View {
        Text(LF("Not provided by %@", source.providerID.displayName))
            .font(.callout).foregroundStyle(.secondary)
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.secondary.opacity(0.06)))
    }
}
