import AppKit
import SwiftUI
import UsageCore

/// Re-opening the app while it is already running (Finder, Spotlight, `open`) brings a hidden
/// pill back. A cold launch does not: the hidden state is kept. This is the way back when the
/// notch hides the menu bar icon.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Set by AppModel (the single instance), so the delegate never creates a second model.
    static var onReopen: (() -> Void)?

    static var terminationGuard = MenuBarIconPolicy.TerminationGuard()

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let event = NSAppleEventManager.shared().currentAppleEvent
        let hasQuitReason = event?.eventID == kAEQuitApplication
            && event?.paramDescriptor(forKeyword: kAEQuitReason) != nil
        return Self.terminationGuard.shouldCancel(at: ProcessInfo.processInfo.systemUptime, hasQuitReason: hasQuitReason)
            ? .terminateCancel : .terminateNow
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        Self.onReopen?()
        return true
    }
}

@main
enum RevlimiterLauncher {
    @MainActor
    static func main() {
        #if DEBUG
        let environment = ProcessInfo.processInfo.environment
        if let directory = environment["REVLIMITER_RENDER_PANEL"] {
            do {
                try PanelSnapshot.render(to: directory, environment: environment)
                exit(0)
            } catch {
                writeStderr(String(localized: "Panel render failed: \(error.localizedDescription)"))
                exit(1)
            }
        }
        #endif
        let lockURL = SnapshotFile.defaultURL.deletingLastPathComponent().appendingPathComponent("instance.lock")
        switch SingleInstanceLock.acquire(at: lockURL) {
        case .acquired(let lock):
            let center = DistributedNotificationCenter.default()
            let observer = center.addObserver(forName: SingleInstanceLock.reopenNotification,
                                              object: nil, queue: .main) { _ in
                MainActor.assumeIsolated {
                    writeStderr("Reopen request received")
                    AppDelegate.onReopen?()
                }
            }
            defer { center.removeObserver(observer) }
            withExtendedLifetime(lock) { RevlimiterApp.main() }
        case .heldByAnother:
            DistributedNotificationCenter.default().postNotificationName(
                SingleInstanceLock.reopenNotification, object: nil, userInfo: nil, deliverImmediately: true
            )
            writeStderr("Revlimiter is already running")
        case .unavailable:
            writeStderr("single-instance check skipped")
            RevlimiterApp.main()
        }
    }

    private static func writeStderr(_ message: String) {
        try? FileHandle.standardError.write(contentsOf: Data((message + "\n").utf8))
    }
}

struct RevlimiterApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel()

    var body: some Scene {
        MenuBarExtra(isInserted: Binding(
            get: { model.settings.menuBarIconPolicy.isInserted },
            set: { inserted in
                let settings = model.settings
                guard let removal = settings.menuBarIconPolicy.removal(for: inserted) else { return }
                AppDelegate.terminationGuard.recordRemoval(at: ProcessInfo.processInfo.systemUptime)
                settings.showFloatingPill = removal.showFloatingPill
                settings.showMenuBarIcon = removal.showMenuBarIcon
            }
        )) {
            PanelView(model: model)
        } label: {
            MenuBarLabel(model: model)
        }
        .menuBarExtraStyle(.window)
    }
}
