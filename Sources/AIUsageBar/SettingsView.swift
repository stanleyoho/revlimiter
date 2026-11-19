import SwiftUI

struct SettingsView: View {
    @Bindable var settings: AppSettings
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("設定").font(.headline)
                Spacer()
                Button("完成", action: close)
            }
            Stepper(value: $settings.warnThreshold, in: settings.warnRange, step: AppSettings.step) {
                Text("警告門檻 \(Int(settings.warnThreshold))%")
            }
            Stepper(value: $settings.criticalThreshold, in: settings.criticalRange, step: AppSettings.step) {
                Text("危險門檻 \(Int(settings.criticalThreshold))%")
            }
            Toggle("開機時啟動", isOn: Binding(get: { settings.launchAtLogin },
                                               set: { settings.setLaunchAtLogin($0) }))
            if let error = settings.launchError {
                Text(error).font(.caption).foregroundStyle(Color(hex: 0xE5484D))
            }
            Toggle("顯示懸浮數字條", isOn: $settings.showFloatingPill)
            Button("回到右上角") { settings.resetPillPosition() }
            Text("關掉後，重新打開 app 就會再出現").font(.caption).foregroundStyle(.secondary)
        }
        .padding(12)
        .onAppear { settings.refreshLaunchStatus() }
    }
}
