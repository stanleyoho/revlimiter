import AppKit
import SwiftUI
import UsageCore

struct PanelLocalization {
    let locale: Locale
    let bundle: Bundle

    func string(_ key: String.LocalizationValue) -> String {
        String(localized: key, bundle: bundle, locale: locale)
    }
}

extension EnvironmentValues {
    @Entry var panelLocalization = PanelLocalization(locale: .current, bundle: .main)
}

struct PanelView: View {
    let model: AppModel
    @State private var showSettings = false

    var body: some View {
        Group {
            if showSettings {
                SettingsView(settings: model.settings, runningVersion: model.runningVersion) { showSettings = false }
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
            if let release = model.availableUpdate {
                HStack {
                    Text(Notifier.updateTitle(for: release))
                        .font(.caption)
                    Spacer()
                    Button("Download") { NSWorkspace.shared.open(release.url) }
                    Button("Hide") { model.hideUpdate() }
                }
            }
            PanelProvidersView(states: states, now: now, warn: model.settings.warnThreshold,
                               critical: model.settings.criticalThreshold)
            HStack {
                Text(latest.map { String(localized: "Updated \(Self.timeFormat.string(from: $0))") } ?? String(localized: "Not updated yet"))
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button { model.openInsights() } label: { Image(systemName: "chart.bar.xaxis") }
                    .buttonStyle(.borderless)
                    .help(String(localized: "Insights"))
                    .accessibilityLabel(Text("Insights"))
                Button { showSettings = true } label: { Image(systemName: "gearshape") }
                    .buttonStyle(.borderless)
                    .help(String(localized: "Settings"))
                    .accessibilityLabel(Text("Settings"))
                Button("Quit") {
                    AppDelegate.terminationGuard.clear()
                    NSApplication.shared.terminate(nil)
                }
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

struct PanelProvidersView: View {
    let states: [ProviderID: ProviderState]
    let now: Date
    let warn: Double
    let critical: Double

    var body: some View {
        VStack(spacing: 0) {
            let providers = ProviderID.allCases.filter { $0 != .claude || states[$0] != nil }
            ForEach(providers, id: \.self) { id in
                if id != providers.first {
                    Divider()
                }
                ProviderCardView(provider: id, state: states[id], now: now, warn: warn, critical: critical)
            }
        }
    }
}
