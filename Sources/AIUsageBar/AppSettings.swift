import Foundation
import Observation
import ServiceManagement

@MainActor @Observable
final class AppSettings {
    static let step = 5.0
    static let range = 50.0...100.0

    @ObservationIgnored private let defaults: UserDefaults

    var warnThreshold: Double {
        didSet { defaults.set(warnThreshold, forKey: "warnThreshold") }
    }
    var criticalThreshold: Double {
        didSet { defaults.set(criticalThreshold, forKey: "criticalThreshold") }
    }
    private(set) var launchAtLogin: Bool
    private(set) var launchError: String?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let warn = defaults.object(forKey: "warnThreshold") as? Double ?? 80
        let critical = defaults.object(forKey: "criticalThreshold") as? Double ?? 95
        let c = min(max(critical, Self.range.lowerBound + Self.step), Self.range.upperBound)
        warnThreshold = min(max(warn, Self.range.lowerBound), c - Self.step)
        criticalThreshold = c
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    /// Warn must stay strictly below critical.
    var warnRange: ClosedRange<Double> { Self.range.lowerBound...(criticalThreshold - Self.step) }
    var criticalRange: ClosedRange<Double> { (warnThreshold + Self.step)...Self.range.upperBound }

    func refreshLaunchStatus() {
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            launchError = nil
        } catch {
            launchError = "無法設定開機啟動：\(error.localizedDescription)"
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}
