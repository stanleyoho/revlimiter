import AppKit
import SwiftUI
import UsageCore

struct MenuBarLabel: View {
    let model: AppModel

    var body: some View {
        let items = DisplayModel.menuBarItems(model.store.states, warn: model.settings.warnThreshold,
                                              critical: model.settings.criticalThreshold, now: Date())
        Image(nsImage: Self.render(items))
    }

    private static func render(_ items: [MenuBarItem]) -> NSImage {
        let isDark = NSApp?.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let primary: Color = isDark ? .white : .black
        let content = HStack(spacing: 8) {
            if items.isEmpty {
                Text("AI –").foregroundStyle(primary)
            } else {
                ForEach(items, id: \.provider) { item in
                    HStack(spacing: 3) {
                        Circle().fill(item.provider.dotColor).frame(width: 7, height: 7)
                        Text(item.text).foregroundStyle(item.severity.tint ?? primary)
                    }
                }
            }
        }
        .font(.system(size: 13, weight: .medium).monospacedDigit())
        .fixedSize()
        .padding(.horizontal, 2)

        let renderer = ImageRenderer(content: content)
        renderer.scale = NSScreen.main?.backingScaleFactor ?? 2
        let image = renderer.nsImage ?? NSImage(size: NSSize(width: 1, height: 1))
        image.isTemplate = false
        return image
    }
}
