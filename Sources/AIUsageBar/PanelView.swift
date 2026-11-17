import AppKit
import SwiftUI
import UsageCore

struct PanelView: View {
    let model: AppModel
    @State private var showSettings = false

    var body: some View {
        Group {
            if showSettings {
                SettingsView(settings: model.settings) { showSettings = false }
            } else {
                // Per-second ticks run only while the panel is on screen.
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    content(now: context.date)
                }
            }
        }
        .frame(width: 340)
    }

    private func content(now: Date) -> some View {
        let states = model.store.states
        let latest = states.values.compactMap(\.lastSuccess).max()
        return VStack(spacing: 10) {
            ForEach(ProviderID.allCases, id: \.self) { id in
                ProviderCardView(provider: id, state: states[id], now: now,
                                 warn: model.settings.warnThreshold,
                                 critical: model.settings.criticalThreshold)
            }
            HStack {
                Text(latest.map { "更新於 \(Self.timeFormat.string(from: $0))" } ?? "尚未更新")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button { showSettings = true } label: { Image(systemName: "gearshape") }
                    .buttonStyle(.borderless)
                Button("結束") { NSApplication.shared.terminate(nil) }
            }
        }
        .padding(12)
    }

    private static let timeFormat: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()
}
