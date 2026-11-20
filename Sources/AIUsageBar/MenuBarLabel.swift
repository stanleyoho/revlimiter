import AppKit
import SwiftUI
import UsageCore

struct MenuBarLabel: View {
    let model: AppModel

    var body: some View {
        let _ = model.store.displayTick  // redraw when a reset passes without new data
        let _ = model.appearanceTick  // re-render when the system appearance changes
        let items = DisplayModel.menuBarItems(model.store.states, warn: model.settings.warnThreshold,
                                              critical: model.settings.criticalThreshold, now: Date())
        Image(nsImage: Self.makeImage(items))
    }

    private nonisolated static let dot: CGFloat = 7
    private nonisolated static let dotGap: CGFloat = 3
    private nonisolated static let itemGap: CGFloat = 8

    /// Sendable snapshot of one drawn segment (RGB components instead of NSColor).
    private struct Segment: Sendable {
        let dotColor: [CGFloat]?
        let text: String
        let textColor: [CGFloat]?
        var stale = false
    }

    nonisolated private static func makeFont() -> NSFont {
        NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)
    }

    /// Drawn lazily: the handler runs at draw time (possibly off the main thread), so it only
    /// captures Sendable values, and `NSColor.labelColor` resolves against the drawing appearance.
    static func makeImage(_ items: [MenuBarItem]) -> NSImage {
        let segments: [Segment] = items.isEmpty
            ? [Segment(dotColor: nil, text: "AI –", textColor: nil)]
            : items.map { Segment(dotColor: $0.provider.rgb, text: $0.text, textColor: $0.isStale ? nil : $0.severity.rgb, stale: $0.isStale) }
        return buildImage(segments)
    }

    // MARK: - Floating pill (brand icons)

    private nonisolated static let iconSize: CGFloat = 14
    private nonisolated static let iconGap: CGFloat = 4
    private nonisolated static let pillItemGap: CGFloat = 10

    /// Brand icons loaded once from the app bundle, keyed by ProviderID rawValue.
    private nonisolated static let icons: [String: CGImage] = {
        var result: [String: CGImage] = [:]
        for (id, file) in [(ProviderID.claude, "claude"), (.codex, "codex"), (.antigravity, "gemini")] {
            guard let url = Bundle.main.url(forResource: file, withExtension: "png"),
                  let src = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { continue }
            result[id.rawValue] = img
        }
        return result
    }()

    private struct PillSegment: Sendable {
        let provider: String
        let dotColor: [CGFloat]?
        let text: String
        let textColor: [CGFloat]?
        let stale: Bool
        let hasIcon: Bool
    }

    /// Like `makeImage`, but draws a brand icon plus the highest percentage per provider.
    static func makePillImage(_ items: [PillItem]) -> NSImage {
        guard !items.isEmpty else { return makeImage([]) }
        let segments = items.map { item -> PillSegment in
            PillSegment(provider: item.provider.rawValue, dotColor: item.provider.rgb, text: item.text,
                               textColor: item.isStale ? nil : item.severity.rgb, stale: item.isStale,
                               hasIcon: icons[item.provider.rawValue] != nil)
        }
        let measureFont = makeFont()
        let widths = segments.map { s -> CGFloat in
            ceil((s.text as NSString).size(withAttributes: [.font: measureFont]).width)
                + (s.hasIcon ? iconSize : dot) + iconGap
        }
        let total = widths.reduce(0, +) + pillItemGap * CGFloat(segments.count - 1) + 4
        let image = NSImage(size: NSSize(width: total, height: 18), flipped: false) { @Sendable rect in
            let font = makeFont()
            var x: CGFloat = 2
            for s in segments {
                if let cg = icons[s.provider] {
                    let r = NSRect(x: x, y: rect.midY - iconSize / 2, width: iconSize, height: iconSize)
                    NSGraphicsContext.current?.cgContext.saveGState()
                    NSGraphicsContext.current?.cgContext.setAlpha(s.stale ? 0.4 : 1)
                    NSGraphicsContext.current?.cgContext.draw(cg, in: r)
                    NSGraphicsContext.current?.cgContext.restoreGState()
                    x += iconSize + iconGap
                } else if let c = s.dotColor {
                    NSColor(srgbRed: c[0], green: c[1], blue: c[2], alpha: s.stale ? 0.4 : 1).setFill()
                    NSBezierPath(ovalIn: NSRect(x: x, y: rect.midY - dot / 2, width: dot, height: dot)).fill()
                    x += dot + iconGap
                }
                let color = s.textColor.map { NSColor(srgbRed: $0[0], green: $0[1], blue: $0[2], alpha: 1) }
                    ?? (s.stale ? NSColor.secondaryLabelColor : NSColor.labelColor)
                let str = NSAttributedString(string: s.text, attributes: [.font: font, .foregroundColor: color])
                let size = str.size()
                str.draw(at: NSPoint(x: x, y: rect.midY - size.height / 2))
                x += ceil(size.width) + pillItemGap
            }
            return true
        }
        image.isTemplate = false
        return image
    }

    nonisolated private static func buildImage(_ segments: [Segment]) -> NSImage {
        let measureFont = makeFont()
        let widths = segments.map { s -> CGFloat in
            ceil((s.text as NSString).size(withAttributes: [.font: measureFont]).width)
                + (s.dotColor == nil ? 0 : dot + dotGap)
        }
        let total = widths.reduce(0, +) + itemGap * CGFloat(max(segments.count - 1, 0)) + 4
        let image = NSImage(size: NSSize(width: total, height: 18), flipped: false) { @Sendable rect in
            let font = makeFont()
            var x: CGFloat = 2
            for s in segments {
                if let c = s.dotColor {
                    NSColor(srgbRed: c[0], green: c[1], blue: c[2], alpha: s.stale ? 0.4 : 1).setFill()
                    NSBezierPath(ovalIn: NSRect(x: x, y: rect.midY - dot / 2, width: dot, height: dot)).fill()
                    x += dot + dotGap
                }
                let color = s.textColor.map { NSColor(srgbRed: $0[0], green: $0[1], blue: $0[2], alpha: 1) }
                    ?? (s.stale ? NSColor.secondaryLabelColor : NSColor.labelColor)
                let str = NSAttributedString(string: s.text, attributes: [.font: font, .foregroundColor: color])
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

private func rgb(_ hex: UInt32) -> [CGFloat] {
    [CGFloat((hex >> 16) & 0xFF) / 255, CGFloat((hex >> 8) & 0xFF) / 255, CGFloat(hex & 0xFF) / 255]
}

extension ProviderID {
    fileprivate var rgb: [CGFloat] {
        switch self {
        case .claude: AIUsageBar.rgb(0xD97757)
        case .codex: AIUsageBar.rgb(0x3FB98A)
        case .antigravity: AIUsageBar.rgb(0x7B83EB)
        }
    }
}

extension Severity {
    fileprivate var rgb: [CGFloat]? {
        switch self {
        case .normal: nil
        case .warning: AIUsageBar.rgb(0xE5A50A)
        case .critical: AIUsageBar.rgb(0xE5484D)
        }
    }
}
