import SwiftUI

struct RingView: View {
    /// nil = no data: empty ring with an en dash.
    let percent: Double?
    let tint: Color

    var body: some View {
        ZStack {
            Circle().stroke(Color.secondary.opacity(0.2), lineWidth: 5)
            Circle()
                .trim(from: 0, to: min(max(percent ?? 0, 0), 100) / 100)
                .stroke(tint, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(percent.map { "\(Int($0.rounded()))%" } ?? "–")
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
        }
        .frame(width: 46, height: 46)
    }
}
