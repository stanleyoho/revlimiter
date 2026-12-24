import CoreGraphics
import Foundation
import Observation
import ServiceManagement
import UsageCore

@MainActor @Observable
final class AppSettings {
    static let step = 5.0
    static let range = 5.0...100.0

    @ObservationIgnored private let defaults: UserDefaults

    var claudeUsageEnabled: Bool {
        didSet { defaults.set(claudeUsageEnabled, forKey: "claudeUsageEnabled") }
    }
    var claudeError: String?
    @ObservationIgnored var changeClaude: ((Bool) -> Void)?
    @ObservationIgnored var checkClaude: (() -> Void)?

    var hiddenProviders: Set<ProviderID> {
        DisplayModel.hiddenProviders(hiddenChoices, claudeEnabled: claudeUsageEnabled)
    }

    var warnThreshold: Double {
        didSet { defaults.set(warnThreshold, forKey: "warnThreshold") }
    }
    var criticalThreshold: Double {
        didSet { defaults.set(criticalThreshold, forKey: "criticalThreshold") }
    }
    var showMenuBarIcon: Bool {
        didSet { defaults.set(showMenuBarIcon, forKey: "showMenuBarIcon") }
    }

    var menuBarIconPolicy: MenuBarIconPolicy {
        MenuBarIconPolicy(showMenuBarIcon: showMenuBarIcon, showFloatingPill: showFloatingPill)
    }

    var showFloatingPill: Bool {
        didSet { defaults.set(showFloatingPill, forKey: "showFloatingPill") }
    }
    var showUsageInMenuBar: Bool {
        didSet { defaults.set(showUsageInMenuBar, forKey: "showUsageInMenuBar") }
    }
    /// Providers removed from the menu bar and the floating pill (panel cards and notifications unaffected).
    private var hiddenChoices: Set<ProviderID> {
        didSet { defaults.set(hiddenChoices.map(\.rawValue).sorted(), forKey: "hiddenProviders") }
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
    /// Opt-in: until this is on, Revlimiter does not open, list or read any agent log folder.
    var insightsEnabled: Bool {
        didSet {
            InsightsPreference.set(insightsEnabled, in: defaults)
            if insightsEnabled != oldValue { onInsightsEnabledChange?() }
        }
    }
    /// Set by AppModel so turning the switch off clears the in-memory results at once.
    @ObservationIgnored var onInsightsEnabledChange: (() -> Void)?
    var checkForUpdates: Bool {
        didSet {
            defaults.set(checkForUpdates, forKey: UpdateChecker.enabledKey)
            if checkForUpdates != oldValue { onCheckForUpdatesChange?() }
        }
    }
    @ObservationIgnored var onCheckForUpdatesChange: (() -> Void)?
    private(set) var launchAtLogin: Bool
    private(set) var launchError: String?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let warn = defaults.object(forKey: "warnThreshold") as? Double ?? 80
        let critical = defaults.object(forKey: "criticalThreshold") as? Double ?? 95
        let c = min(max(critical, Self.range.lowerBound + Self.step), Self.range.upperBound)
        warnThreshold = min(max(warn, Self.range.lowerBound), c - Self.step)
        criticalThreshold = c
        showMenuBarIcon = defaults.object(forKey: "showMenuBarIcon") as? Bool ?? true
        showFloatingPill = defaults.object(forKey: "showFloatingPill") as? Bool ?? true
        showUsageInMenuBar = defaults.object(forKey: "showUsageInMenuBar") as? Bool ?? true
        insightsEnabled = InsightsPreference.isEnabled(defaults)
        checkForUpdates = UpdateChecker.isEnabled(in: defaults)
        claudeUsageEnabled = defaults.bool(forKey: "claudeUsageEnabled")
        hiddenChoices = Set((defaults.stringArray(forKey: "hiddenProviders") ?? []).compactMap(ProviderID.init(rawValue:)))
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

    func setVisible(_ provider: ProviderID, _ visible: Bool) {
        if visible { hiddenChoices.remove(provider) } else { hiddenChoices.insert(provider) }
    }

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
