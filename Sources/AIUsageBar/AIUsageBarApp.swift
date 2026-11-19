import AppKit
import SwiftUI
import UsageCore

/// Re-opening the app (Finder, Spotlight, `open`) brings a hidden pill back, so turning it off
/// can never lock out the panel (e.g. when the notch hides the menu bar icon).
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Set by AppModel (the single instance), so the delegate never creates a second model.
    static var onReopen: (() -> Void)?

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        Self.onReopen?()
        return true
    }
}

@main
struct AIUsageBarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel()

    var body: some Scene {
        MenuBarExtra {
            PanelView(model: model)
        } label: {
            MenuBarLabel(model: model)
        }
        .menuBarExtraStyle(.window)
    }
}
