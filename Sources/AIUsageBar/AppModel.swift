import Foundation
import Observation
import UsageCore

@MainActor @Observable
final class AppModel {
    let store = UsageStore()
    let settings = AppSettings()
    @ObservationIgnored private let notifier = Notifier()
    @ObservationIgnored private var poller: ProviderPoller?
    @ObservationIgnored private var tracker: ThresholdTracker
    private static let trackerKey = "thresholdTracker"

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.trackerKey),
           let saved = try? JSONDecoder().decode(ThresholdTracker.self, from: data) {
            tracker = saved
        } else {
            tracker = ThresholdTracker()
        }

        let runner = ProcessCommandRunner()
        let http = URLSessionHTTPClient()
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
        notifier.requestAuthorization()
        let poller = ProviderPoller(providers: providers, store: store)
        self.poller = poller
        poller.start()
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
