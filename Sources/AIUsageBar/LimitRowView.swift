import SwiftUI
import UsageCore

struct LimitRowView: View {
    let limit: UsageLimit
    let now: Date
    let warn: Double
    let critical: Double
    var title: String? = nil

    var body: some View {
        let percent = DisplayModel.effectivePercent(limit, now: now)
        let tint = Severity.of(percent, warn: warn, critical: critical).tint ?? Color.accentColor
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(title ?? limit.label).font(.caption)
                Spacer()
                Text(countdown).font(.caption2).foregroundStyle(.secondary)
                Text("\(Int(percent.rounded()))%")
                    .font(.caption.monospacedDigit())
                    .frame(width: 38, alignment: .trailing)
            }
            ProgressView(value: min(max(percent, 0), 100), total: 100).tint(tint)
        }
    }

    private var countdown: String {
        if let resetsAt = limit.resetsAt, resetsAt <= now { return "已 reset，等待更新" }
        return ResetFormatter.short(from: now, to: limit.resetsAt)
    }
}
