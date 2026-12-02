import AppKit
import Foundation
import UserNotifications
import Observation
import UsageCore

@MainActor @Observable
final class AppModel {
    let store = UsageStore()
    let settings: AppSettings
    let insights: InsightsModel
    let runningVersion: String?
    private(set) var availableUpdate: UpdateRelease?
    @ObservationIgnored private let updateChecker: UpdateChecker
    @ObservationIgnored private var updateSchedule: Task<Void, Never>?
    @ObservationIgnored private var isPostingUpdate = false
    @ObservationIgnored private let insightsWindow = InsightsWindowController()
    @ObservationIgnored private let snapshotFile = SnapshotFile(url: SnapshotFile.defaultURL)
    @ObservationIgnored private let notifier = Notifier()
    @ObservationIgnored private var poller: ProviderPoller?
    @ObservationIgnored private var tracker: ThresholdTracker
    @ObservationIgnored private var pill: FloatingPillController?
    /// Bumped when the app's effective appearance changes so the menu bar label re-renders.
    private(set) var appearanceTick = 0
    @ObservationIgnored private var appearanceObservation: NSKeyValueObservation?
    @ObservationIgnored private let notificationDelegate = NotificationDelegate()
    private static let trackerKey = "thresholdTracker"

    init() {
        let settings = AppSettings()
        self.settings = settings
        let insights = InsightsModel(settings: settings)
        self.insights = insights
        insightsWindow.attach(insights)
        settings.onInsightsEnabledChange = { [weak insights] in insights?.enabledChanged() }
        if let data = UserDefaults.standard.data(forKey: Self.trackerKey),
           let saved = try? JSONDecoder().decode(ThresholdTracker.self, from: data) {
            tracker = saved
        } else {
            tracker = ThresholdTracker()
        }

        let runner = ProcessCommandRunner()
        let http = URLSessionHTTPClient()
        let updateChecker = UpdateChecker(
            runningVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
            client: http
        )
        self.updateChecker = updateChecker
        runningVersion = updateChecker.runningVersion
        availableUpdate = updateChecker.visibleRelease
        let localHTTP = LocalhostTrustingHTTPClient()
        let codexDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex")
        let providers: [any UsageProvider] = [
            ClaudeProvider(runner: runner, http: http),
            CodexProvider(http: http,
                          authFile: codexDir.appendingPathComponent("auth.json"),
                          sessionsDir: codexDir.appendingPathComponent("sessions")),
            AntigravityProvider(runner: runner, http: localHTTP),
        ]

        store.onSnapshot = { [weak self] snapshot in
            MainActor.assumeIsolated { self?.handle(snapshot) }
        }
        if Bundle.main.bundleURL.pathExtension == "app" {
            UNUserNotificationCenter.current().delegate = notificationDelegate
        }
        notifier.requestAuthorization()
        settings.onCheckForUpdatesChange = { [weak self] in self?.updatePreferenceChanged() }
        updateSchedule = Task { [weak self] in
            while !Task.isCancelled, self != nil {
                await self?.refreshUpdate()
                do { try await Task.sleep(for: .seconds(30 * 60)) } catch { return }
            }
        }
        appearanceObservation = NSApplication.shared.observe(\.effectiveAppearance) { [weak self] _, _ in
            Task { @MainActor in self?.appearanceTick += 1 }
        }
        let poller = ProviderPoller(providers: providers, store: store)
        self.poller = poller
        store.restore(snapshotFile.load())
        store.restoreNextAttempts(snapshotFile.loadNextAttempts())
        store.onScheduleNext = { [weak self] _ in
            MainActor.assumeIsolated { self?.persist() }
        }
        poller.start()
        pill = FloatingPillController(model: self)
        AppDelegate.onReopen = { [weak self] in self?.settings.showFloatingPill = true }
    }

    deinit { updateSchedule?.cancel() }

    func openInsights() { insightsWindow.show(model: self) }

    func hideUpdate() {
        updateChecker.dismissVisibleRelease()
        availableUpdate = updateChecker.visibleRelease
    }

    private func updatePreferenceChanged() {
        availableUpdate = updateChecker.visibleRelease
        guard settings.checkForUpdates else { return }
        Task { [weak self] in await self?.refreshUpdate() }
    }

    private func refreshUpdate() async {
        let notification = await updateChecker.checkIfDue()
        availableUpdate = updateChecker.visibleRelease
        guard let notification, !isPostingUpdate else { return }
        isPostingUpdate = true
        Task { [weak self] in
            guard let self else { return }
            defer { isPostingUpdate = false }
            let posted = try? await notifier.postUpdate(notification) { self.settings.checkForUpdates }
            if posted == true { updateChecker.markNotified(notification.version) }
        }
    }

    /// Saves snapshots plus next-attempt times so a restart honours backoff. Non-fatal.
    private func persist() {
        try? snapshotFile.save(store.states.compactMapValues(\.snapshot),
                               nextAttempts: store.states.compactMapValues(\.nextAttemptAt))
    }

    private func handle(_ snapshot: ProviderSnapshot) {
        let now = Date()
        let alerts = tracker.alerts(for: snapshot,
                                    thresholds: [settings.warnThreshold, settings.criticalThreshold],
                                    now: now)
        if let data = try? JSONEncoder().encode(tracker) {
            UserDefaults.standard.set(data, forKey: Self.trackerKey)
        }
        for alert in alerts { notifier.post(alert, now: now) }
    }
}

/// Without this, notifications are swallowed while the app is frontmost (e.g. panel open),
/// yet the tracker has already marked them as sent.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate, Sendable {
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
              let value = response.notification.request.content.userInfo[Notifier.updateReleaseURLKey] as? String else { return }
        await MainActor.run {
            if let url = UpdateChecker.validatedReleaseURL(value) { NSWorkspace.shared.open(url) }
        }
    }
}
