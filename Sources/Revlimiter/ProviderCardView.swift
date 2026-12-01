import SwiftUI
import UsageCore

struct ProviderCardView: View {
    let provider: ProviderID
    let state: ProviderState?
    let now: Date
    let warn: Double
    let critical: Double

    var body: some View {
        let snapshot = state?.snapshot
        let top = snapshot.flatMap { DisplayModel.mostCritical($0, now: now) }
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                if let top {
                    RingView(percent: top.percentUsed,
                             tint: Severity.of(top.percentUsed, warn: warn, critical: critical).tint ?? provider.dotColor)
                } else {
                    RingView(percent: nil, tint: .secondary)
                }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Circle().fill(provider.dotColor).frame(width: 8, height: 8)
                        Text(provider.displayName).font(.headline)
                        if let badge = snapshot?.planBadge {
                            Text(badge).font(.caption2)
                                .padding(.horizontal, 5).padding(.vertical, 1)
                                .background(Capsule().fill(Color.secondary.opacity(0.2)))
                        }
                    }
                }
                Spacer()
                if let top {
                    Text(verbatim: "↻ \(resetText(top))").font(.caption).foregroundStyle(.secondary)
                }
            }
            if let snapshot {
                let split = DisplayModel.splitByModel(snapshot.limits)
                ForEach(split.general, id: \.id) { limit in
                    LimitRowView(limit: limit, now: now, warn: warn, critical: critical)
                }
                if !split.modelScoped.isEmpty {
                    HStack {
                        Text("Model-specific").font(.caption2).foregroundStyle(.secondary)
                        VStack { Divider() }
                    }
                    ForEach(split.modelScoped, id: \.id) { limit in
                        LimitRowView(limit: limit, now: now, warn: warn, critical: critical, title: limit.model)
                    }
                }
            }
            ForEach(statusLines, id: \.self) { line in
                Text(line).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.08)))
    }

    private func resetText(_ limit: UsageLimit) -> String {
        if let resetsAt = limit.resetsAt, resetsAt <= now { return String(localized: "Reset") }
        return ResetFormatter.short(from: now, to: limit.resetsAt)
    }

    private var statusLines: [String] {
        var lines: [String] = []
        if let error = state?.lastError {
            lines.append(DisplayModel.statusMessage(for: error, provider: provider,
                                                    nextAttemptAt: state?.nextAttemptAt, now: now))
        }
        if let state, state.isStale(now: now), let last = state.lastSuccess {
            lines.append(String(localized: "Data from \(Int(now.timeIntervalSince(last)) / 60) min ago"))
        }
        if let note = state?.snapshot?.note { lines.append(note) }
        return lines
    }
}
