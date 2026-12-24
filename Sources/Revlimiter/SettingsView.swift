import SwiftUI
import UsageCore

struct SettingsView: View {
    @Bindable var settings: AppSettings
    let runningVersion: String?
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Settings").font(.headline)
                Spacer()
                Button("Done", action: close)
            }
            Stepper(value: $settings.warnThreshold, in: settings.warnRange, step: AppSettings.step) {
                Text("Warning at \(Int(settings.warnThreshold))%")
            }
            Stepper(value: $settings.criticalThreshold, in: settings.criticalRange, step: AppSettings.step) {
                Text("Critical at \(Int(settings.criticalThreshold))%")
            }
            Toggle("Launch at login", isOn: Binding(get: { settings.launchAtLogin },
                                               set: { settings.setLaunchAtLogin($0) }))
            if let error = settings.launchError {
                Text(error).font(.caption).foregroundStyle(Color(hex: 0xE5484D))
            }
            Toggle("Show floating pill", isOn: $settings.showFloatingPill)
            Text("If you turn it off, it comes back the next time you open the app").font(.caption).foregroundStyle(.secondary)
            Button("Move to top right") { settings.resetPillPosition() }
            Divider()
            Toggle("Turn on Insights", isOn: $settings.insightsEnabled)
            Text("Reads your Claude Code, Codex and Gemini logs on this Mac to show usage history. Nothing is uploaded or saved.")
                .font(.caption).foregroundStyle(.secondary)
            Divider()
            Toggle("Show Claude usage", isOn: Binding(get: { settings.claudeUsageEnabled },
                                                      set: { settings.changeClaude?($0) }))
            Text("Adds Revlimiter to the status line in ~/.claude/settings.json. Your current status line keeps working. Turn this off to restore it.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Link("Still missing?", destination: URL(string: "https://github.com/stanleyoho/revlimiter#claude-code")!)
                .font(.caption)
            if let error = settings.claudeError {
                Text(error).font(.caption).foregroundStyle(Color(hex: 0xE5484D)).fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            Toggle("Check for updates automatically", isOn: $settings.checkForUpdates)
            Text("Checks GitHub (\(UpdateChecker.requestHost)) once a day for updates.")
                .font(.caption).foregroundStyle(.secondary)
            let version = runningVersion ?? String(localized: "dev")
            Text("Version \(version)").font(.caption).foregroundStyle(.secondary)
            Divider()
            Text("Menu bar").font(.subheadline.bold())
            Toggle("Show menu bar icon", isOn: $settings.showMenuBarIcon)
            Text("When off, click the floating pill to open the panel. If the pill is off too, the icon comes back.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Toggle("Show usage in menu bar", isOn: $settings.showUsageInMenuBar)
                .disabled(!settings.menuBarIconPolicy.isInserted)
            ForEach(ProviderID.allCases.filter { $0 != .claude || settings.claudeUsageEnabled }, id: \.self) { provider in
                Toggle(isOn: Binding(get: { !settings.hiddenProviders.contains(provider) },
                                     set: { settings.setVisible(provider, $0) })) {
                    Text(verbatim: provider.displayName)
                }
            }
            Text("Turned-off services are also hidden from the floating pill").font(.caption).foregroundStyle(.secondary)
        }
        .padding(12)
        .onAppear { settings.refreshLaunchStatus(); settings.checkClaude?() }
    }
}
