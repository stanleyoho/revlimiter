import CoreGraphics
import Foundation
import Observation
import ServiceManagement

@MainActor @Observable
final class AppSettings {
    static let step = 5.0
    static let range = 5.0...100.0

    @ObservationIgnored private let defaults: UserDefaults

    var warnThreshold: Double {
        didSet { defaults.set(warnThreshold, forKey: "warnThreshold") }
    }
    var criticalThreshold: Double {
        didSet { defaults.set(criticalThreshold, forKey: "criticalThreshold") }
    }
    var showFloatingPill: Bool {
        didSet { defaults.set(showFloatingPill, forKey: "showFloatingPill") }
    }
    /// Saved top-right point of the floating pill; nil means the default position.
    var pillTopRight: CGPoint? {
        didSet {
            if let p = pillTopRight {
                defaults.set(Double(p.x), forKey: "pillTopRightX")
                defaults.set(Double(p.y), forKey: "pillTopRightY")
            } else {
                defaults.removeObject(forKey: "pillTopRightX")
                defaults.removeObject(forKey: "pillTopRightY")
            }
        }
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
        showFloatingPill = defaults.object(forKey: "showFloatingPill") as? Bool ?? true
        if let x = defaults.object(forKey: "pillTopRightX") as? Double,
           let y = defaults.object(forKey: "pillTopRightY") as? Double {
            pillTopRight = CGPoint(x: x, y: y)
        } else {
            pillTopRight = nil
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    /// Warn must stay strictly below critical.
    var warnRange: ClosedRange<Double> { Self.range.lowerBound...(criticalThreshold - Self.step) }
    var criticalRange: ClosedRange<Double> { (warnThreshold + Self.step)...Self.range.upperBound }

    func resetPillPosition() { pillTopRight = nil }

    func refreshLaunchStatus() {
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            launchError = nil
        } catch {
            launchError = String(localized: "Couldn't set launch at login: \(error.localizedDescription)")
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}
