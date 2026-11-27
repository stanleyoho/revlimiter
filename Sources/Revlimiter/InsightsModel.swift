import AppKit
import Foundation
import Observation
import SwiftUI
import UsageCore

enum InsightsTab: CaseIterable, Hashable {
    case usage, calendar, insights, fun

    var title: String {
        switch self {
        case .usage: L("Usage")
        case .calendar: L("Calendar")
        case .insights: L("Insights")
        case .fun: L("Fun stats")
        }
    }
}

/// Holds the latest scan in memory only. Scans run while the Insights window is open and the switch is on.
@MainActor @Observable
final class InsightsModel {
    private(set) var result: InsightsScanResult?
    var source: InsightsSource = .claude
    var tab: InsightsTab = .usage

    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var windowOpen = false
    @ObservationIgnored static let refreshInterval: Duration = .seconds(5 * 60)

    init(settings: AppSettings) { self.settings = settings }

    var isEnabled: Bool { settings.insightsEnabled }
    var isCalculating: Bool { isEnabled && result == nil }

    func windowDidOpen() {
        windowOpen = true
        startIfNeeded()
    }

    func windowDidClose() {
        windowOpen = false
        stop()
        result = nil
    }

    /// Called when the Settings switch or the opt-in button changes.
    func enabledChanged() {
        if settings.insightsEnabled {
            startIfNeeded()
        } else {
            stop()
            result = nil
        }
    }

    private func startIfNeeded() {
        guard windowOpen, settings.insightsEnabled, task == nil else { return }
        task = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, self.settings.insightsEnabled else { return }
                let work = Task.detached(priority: .utility) {
                    InsightsScanner().scan(enabled: true, isCancelled: { Task.isCancelled })
                }
                let scanned = await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
                if Task.isCancelled { return }
                if self.settings.insightsEnabled, let scanned { self.result = scanned }
                try? await Task.sleep(for: Self.refreshInterval)
            }
        }
    }

    private func stop() {
        task?.cancel()
        task = nil
    }
}

/// One reusable "Insights" window.
@MainActor
final class InsightsWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?

    func show(model: AppModel) {
        if let window {
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
            NSApplication.shared.activate(ignoringOtherApps: true)
            return
        }
        let controller = NSHostingController(rootView: InsightsView(model: model))
        let window = NSWindow(contentViewController: controller)
        window.title = L("Insights")
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.setContentSize(NSSize(width: 680, height: 760))
        window.minSize = NSSize(width: 560, height: 520)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        self.window = window
        model.insights.windowDidOpen()
        window.makeKeyAndOrderFront(nil)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    private var insights: InsightsModel?

    func attach(_ insights: InsightsModel) { self.insights = insights }

    func windowWillClose(_ notification: Notification) {
        window = nil
        insights?.windowDidClose()
    }
}
