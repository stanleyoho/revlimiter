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
                Text(verbatim: "\(Int(percent.rounded()))%")
                    .font(.caption.monospacedDigit())
                    .frame(width: 38, alignment: .trailing)
            }
            // Not ProgressView: the system bar repaints in a different control/window state across the
            // popover's open animation, which shows as a light -> dark -> light flicker. Fixed colours do not.
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.15))
                    Capsule().fill(tint).frame(width: geo.size.width * min(max(percent, 0), 100) / 100)
                }
            }
            .frame(height: 5)
        }
    }

    private var countdown: String {
        if let resetsAt = limit.resetsAt, resetsAt <= now { return String(localized: "Reset, waiting for update") }
        return ResetFormatter.short(from: now, to: limit.resetsAt)
    }
}
