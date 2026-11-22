import SwiftUI

struct SettingsView: View {
    @Bindable var settings: AppSettings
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
        }
        .padding(12)
        .onAppear { settings.refreshLaunchStatus() }
    }
}
