import SwiftUI

struct RingView: View {
    @Environment(\.panelLocalization) private var localization
    /// nil = no data: empty ring with an en dash.
    let percent: Double?
    let tint: Color

    var body: some View {
        let roundedPercent = percent.map { Int($0.rounded()) }
        ZStack {
            Circle().stroke(Color.secondary.opacity(0.2), lineWidth: 4)
            Circle()
                .trim(from: 0, to: min(max(percent ?? 0, 0), 100) / 100)
                .stroke(tint, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(roundedPercent.map { String($0) } ?? "–")
                .font(.system(size: 19, weight: .semibold).monospacedDigit())
                .foregroundStyle(.primary)
        }
        .padding(2)
        .frame(width: 52, height: 52)
        .accessibilityElement()
        .accessibilityLabel(Text(roundedPercent.map { localization.string("\($0)%") }
                                 ?? localization.string("No limit data yet")))
    }
}
