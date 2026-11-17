import AppKit
import SwiftUI
import UsageCore

struct MenuBarLabel: View {
    let model: AppModel

    var body: some View {
        let _ = model.appearanceTick  // re-render when the system appearance changes
        let items = DisplayModel.menuBarItems(model.store.states, warn: model.settings.warnThreshold,
                                              critical: model.settings.criticalThreshold, now: Date())
        Image(nsImage: Self.makeImage(items))
    }

    private static let font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)
    private static let dot: CGFloat = 7
    private static let dotGap: CGFloat = 3
    private static let itemGap: CGFloat = 8

    private struct Segment { let provider: ProviderID?; let text: String; let color: NSColor? }

    /// Drawn lazily: the handler runs at draw time, so `NSColor.labelColor` resolves against
    /// the appearance of whatever is drawing it (the menu bar), not the app's appearance.
    static func makeImage(_ items: [MenuBarItem]) -> NSImage {
        let segments: [Segment] = items.isEmpty
            ? [Segment(provider: nil, text: "AI –", color: nil)]
            : items.map { Segment(provider: $0.provider, text: $0.text, color: $0.severity.nsTint) }
        func width(_ s: Segment) -> CGFloat {
            let t = (s.text as NSString).size(withAttributes: [.font: font]).width
            return ceil(t) + (s.provider == nil ? 0 : dot + dotGap)
        }
        let total = segments.map(width).reduce(0, +) + itemGap * CGFloat(max(segments.count - 1, 0)) + 4
        let image = NSImage(size: NSSize(width: total, height: 18), flipped: false) { rect in
            var x: CGFloat = 2
            for s in segments {
                if let provider = s.provider {
                    provider.nsDotColor.setFill()
                    NSBezierPath(ovalIn: NSRect(x: x, y: rect.midY - dot / 2, width: dot, height: dot)).fill()
                    x += dot + dotGap
                }
                let str = NSAttributedString(string: s.text, attributes: [
                    .font: font, .foregroundColor: s.color ?? NSColor.labelColor])
                let size = str.size()
                str.draw(at: NSPoint(x: x, y: rect.midY - size.height / 2))
                x += ceil(size.width) + itemGap
            }
            return true
        }
        image.isTemplate = false
        return image
    }
}

extension ProviderID {
    fileprivate var nsDotColor: NSColor {
        switch self {
        case .claude: NSColor(srgbRed: 0xD9 / 255, green: 0x77 / 255, blue: 0x57 / 255, alpha: 1)
        case .codex: NSColor(srgbRed: 0x3F / 255, green: 0xB9 / 255, blue: 0x8A / 255, alpha: 1)
        case .antigravity: NSColor(srgbRed: 0x7B / 255, green: 0x83 / 255, blue: 0xEB / 255, alpha: 1)
        }
    }
}

extension Severity {
    fileprivate var nsTint: NSColor? {
        switch self {
        case .normal: nil
        case .warning: NSColor(srgbRed: 0xE5 / 255, green: 0xA5 / 255, blue: 0x0A / 255, alpha: 1)
        case .critical: NSColor(srgbRed: 0xE5 / 255, green: 0x48 / 255, blue: 0x4D / 255, alpha: 1)
        }
    }
}
