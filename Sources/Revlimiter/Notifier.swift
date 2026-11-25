import Foundation
import UserNotifications
import UsageCore

@MainActor
final class Notifier {
    /// UNUserNotificationCenter traps when not running from an .app bundle (e.g. `swift run`).
    private var center: UNUserNotificationCenter? {
        Bundle.main.bundleURL.pathExtension == "app" ? UNUserNotificationCenter.current() : nil
    }

    func requestAuthorization() {
        center?.requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func post(_ alert: ThresholdAlert, now: Date = Date()) {
        guard let center else { return }
        let content = UNMutableNotificationContent()
        content.title = Self.title(for: alert)
        content.body = Self.body(for: alert, now: now)
        content.sound = .default
        center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    static func title(for alert: ThresholdAlert) -> String {
        String(localized: "\(alert.provider.displayName) · \(alert.limitLabel) at \(Int(alert.percent.rounded()))%")
    }

    static func body(for alert: ThresholdAlert, now: Date) -> String {
        guard let resetsAt = alert.resetsAt else { return "" }
        return String(localized: "resets in \(ResetFormatter.short(from: now, to: resetsAt))")
    }
}
