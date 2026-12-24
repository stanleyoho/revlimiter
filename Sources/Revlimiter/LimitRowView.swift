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
            HStack(alignment: providerTint == nil ? .center : .firstTextBaseline,
                   spacing: providerTint == nil ? nil : 6) {
                Text(title ?? limit.label).font(providerTint == nil ? .caption : .callout)
                    .fixedSize(horizontal: false, vertical: providerTint != nil)
                    .layoutPriority(providerTint == nil ? 0 : 1)
                Spacer(minLength: providerTint == nil ? nil : 0)
                Text(countdown).font(.caption2).foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: providerTint != nil)
                Text(verbatim: "\(Int(percent.rounded()))%")
                    .font((providerTint == nil ? Font.caption : .callout.bold()).monospacedDigit())
                    .foregroundStyle(.primary)
                    .fixedSize()
                    .frame(minWidth: 38, maxWidth: providerTint == nil ? 38 : nil, alignment: .trailing)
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

    private var countdown: String {
        if let resetsAt = limit.resetsAt, resetsAt <= now { return localization.string("Reset, waiting for update") }
        return ResetFormatter.short(from: now, to: limit.resetsAt, locale: localization.locale)
    }
}
