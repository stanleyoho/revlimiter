import SwiftUI
import UsageCore

struct LimitRowView: View {
    @Environment(\.panelLocalization) private var localization
    let limit: UsageLimit
    let now: Date
    let warn: Double
    let critical: Double
    var title: String? = nil
    var providerTint: Color? = nil
    var isStale = false

    var body: some View {
        let percent = DisplayModel.effectivePercent(limit, now: now)
        let tint = Severity.of(percent, warn: warn, critical: critical).tint ?? providerTint ?? .accentColor
        let barHeight: CGFloat = providerTint == nil ? 5 : 7
        VStack(alignment: .leading, spacing: 3) {
            if providerTint != nil {
                panelHeader(percent: percent)
            } else {
                HStack {
                    Text(title ?? limit.label).font(.caption)
                    Spacer()
                    Text(countdown).font(.caption2).foregroundStyle(.secondary)
                        .multilineTextAlignment(.trailing)
                    Text(verbatim: "\(Int(percent.rounded()))%")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.primary)
                        .fixedSize()
                        .frame(width: 38, alignment: .trailing)
                }
            }
            // Not ProgressView: the system bar repaints in a different control/window state across the
            // popover's open animation, which shows as a light -> dark -> light flicker. Fixed colours do not.
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.15))
                    Capsule().fill(tint).frame(width: geo.size.width * min(max(percent, 0), 100) / 100)
                    if providerTint != nil, let elapsed = DisplayModel.elapsedFraction(limit, now: now),
                       (0.02...0.98).contains(elapsed) {
                        let description = localization.string("\(Int((elapsed * 100).rounded()))% of this window has passed")
                        Rectangle().fill(Color.primary.opacity(isStale ? 0.35 : 1))
                            .frame(width: 2, height: barHeight + 4)
                            .position(x: geo.size.width * elapsed, y: barHeight / 2)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(Text(description))
                            .help(Text(description))
                    }
                }
            }
            .frame(height: barHeight)
        }
    }

    private func panelHeader(percent: Double) -> some View {
        let title = Text(title ?? limit.label).font(.callout).lineLimit(1)
        let time = Text(countdown).font(.caption2).foregroundStyle(.secondary)
        let value = Text(verbatim: "\(Int(percent.rounded()))%")
            .font(.callout.bold().monospacedDigit())
            .foregroundStyle(.primary)
            .fixedSize()
            .frame(minWidth: 38, alignment: .trailing)

        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                title.fixedSize()
                Spacer(minLength: 0)
                time.fixedSize()
                value
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    title.minimumScaleFactor(0.85).layoutPriority(1)
                    Spacer(minLength: 0)
                    value
                }
                time.fixedSize()
            }
        }
    }

    private var countdown: String {
        if let resetsAt = limit.resetsAt, resetsAt <= now { return localization.string("Reset, waiting for update") }
        return ResetFormatter.short(from: now, to: limit.resetsAt, locale: localization.locale)
    }
}
