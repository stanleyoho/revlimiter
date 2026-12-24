import SwiftUI
import UsageCore

struct ProviderCardView: View {
    @Environment(\.panelLocalization) private var localization
    let provider: ProviderID
    let state: ProviderState?
    let now: Date
    let warn: Double
    let critical: Double

    var body: some View {
        let snapshot = state?.snapshot
        let top = snapshot.flatMap { DisplayModel.mostCritical($0, now: now) }
        HStack(alignment: .center, spacing: 10) {
            if let top {
                RingView(percent: top.percentUsed,
                         tint: Severity.of(top.percentUsed, warn: warn, critical: critical).tint ?? provider.dotColor)
            } else {
                RingView(percent: nil, tint: .secondary)
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Circle().fill(provider.dotColor).frame(width: 8, height: 8)
                    Text(provider.displayName(bundle: localization.bundle, locale: localization.locale))
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                    if let badge = snapshot?.planBadge {
                        Text(badge).font(.caption2)
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .background(Capsule().fill(Color.secondary.opacity(0.2)))
                            .fixedSize()
                    }
                }
                if snapshot?.limits.isEmpty != false, state?.lastError == nil {
                    Text(localization.string("No limit data yet"))
                        .font(.caption).foregroundStyle(.secondary)
                }
                if let snapshot {
                    let split = DisplayModel.splitByModel(snapshot.limits)
                    let isStale = state?.isStale(now: now) ?? true
                    ForEach(DisplayModel.panelGeneralRows(split.general, provider: provider, now: now)) { row in
                        let count = row.memberNames.count
                        if count > 1 {
                            let group = groupLabel(row.limit)
                            let names = row.memberNames.joined(separator: localization.string(", "))
                            VStack(alignment: .leading, spacing: 3) {
                                LimitRowView(limit: row.limit, now: now, warn: warn, critical: critical,
                                             title: localization.string("\(group) · \(count) models"),
                                             providerTint: provider.dotColor, isStale: isStale)
                                Text(localization.string("These \(count) models show the same values: \(names)"))
                                    .font(.caption).foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        } else {
                            LimitRowView(limit: row.limit, now: now, warn: warn, critical: critical,
                                         providerTint: provider.dotColor, isStale: isStale)
                        }
                    }
                    if !split.modelScoped.isEmpty {
                        HStack {
                            Text(localization.string("Model-specific")).font(.caption2).foregroundStyle(.secondary)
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
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(10)
    }

    private func groupLabel(_ limit: UsageLimit) -> String {
        switch limit.group {
        case .session: localization.string("5-hour")
        case .weekly: localization.string("Weekly")
        case .other: limit.label
        }
    }

    private var statusLines: [String] {
        var lines: [String] = []
        if let error = state?.lastError {
            lines.append(DisplayModel.statusMessage(for: error, provider: provider,
                                                    nextAttemptAt: state?.nextAttemptAt, now: now))
        }
        if let state, state.isStale(now: now), let last = state.lastSuccess {
            lines.append(localization.string("Data from \(Int(now.timeIntervalSince(last)) / 60) min ago"))
        }
        if let note = state?.snapshot?.note { lines.append(note) }
        return lines
    }
}
