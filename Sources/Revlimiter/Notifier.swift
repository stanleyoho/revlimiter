import Foundation
import UserNotifications
import UsageCore

@MainActor
final class Notifier {
    nonisolated static let updateReleaseURLKey = "updateReleaseURL"

    /// UNUserNotificationCenter traps when not running from an .app bundle (e.g. `swift run`).
    private var center: UNUserNotificationCenter? {
        Bundle.main.bundleURL.pathExtension == "app" ? UNUserNotificationCenter.current() : nil
    }

    func requestAuthorization() {
        center?.requestAuthorization(options: [.alert, .sound]) { @Sendable _, _ in }
    }

    func post(_ alert: ThresholdAlert, now: Date = Date()) {
        guard let center else { return }
        let content = UNMutableNotificationContent()
        content.title = Self.title(for: alert)
        content.body = Self.body(for: alert, now: now)
        content.sound = .default
        center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    func postUpdate(_ release: UpdateRelease, isEnabled: () -> Bool) async throws -> Bool {
        guard let center else { return false }
        var status = await authorizationStatus(for: center)
        if status == .notDetermined {
            _ = try await requestAuthorization(for: center)
            status = await authorizationStatus(for: center)
        }
        guard (status == .authorized || status == .provisional), isEnabled() else { return false }
        let content = UNMutableNotificationContent()
        content.title = Self.updateTitle(for: release)
        content.body = String(localized: "Click to open the download page")
        content.sound = .default
        content.userInfo = [Self.updateReleaseURLKey: release.url.absoluteString]
        try await add(UNNotificationRequest(identifier: "update-\(release.version)", content: content, trigger: nil), to: center)
        return true
    }

    private func authorizationStatus(for center: UNUserNotificationCenter) async -> UNAuthorizationStatus {
        await withCheckedContinuation { continuation in
            center.getNotificationSettings { @Sendable settings in
                continuation.resume(returning: settings.authorizationStatus)
            }
        }
    }

    private func requestAuthorization(for center: UNUserNotificationCenter) async throws -> Bool {
        try await withCheckedThrowingContinuation { continuation in
            center.requestAuthorization(options: [.alert, .sound]) { @Sendable granted, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: granted)
                }
            }
        }
    }

    private func add(_ request: UNNotificationRequest, to center: UNUserNotificationCenter) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            center.add(request) { @Sendable error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }

    static func updateTitle(for release: UpdateRelease) -> String {
        String(localized: "Revlimiter \(release.version) is available")
    }

    static func title(for alert: ThresholdAlert) -> String {
        String(localized: "\(alert.provider.displayName) · \(alert.limitLabel) at \(Int(alert.percent.rounded()))%")
    }

    static func body(for alert: ThresholdAlert, now: Date) -> String {
        guard let resetsAt = alert.resetsAt else { return "" }
        return String(localized: "resets in \(ResetFormatter.short(from: now, to: resetsAt))")
    }
}
