import SwiftUI
import UsageCore

@main
struct AIUsageBarApp: App {
    var body: some Scene {
        MenuBarExtra("AI", systemImage: "gauge") {
            Text("AI Usage")
        }
    }
}
