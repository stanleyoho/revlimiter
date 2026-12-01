import AppKit
import SwiftUI
import UsageCore

struct MenuBarLabel: View {
    let model: AppModel

    var body: some View {
        let _ = model.store.displayTick  // redraw when a reset passes without new data
        let _ = model.appearanceTick  // re-render when the system appearance changes
        let settings = model.settings
        let hidden = settings.hiddenProviders
        if DisplayModel.showsGlyph(showUsage: settings.showUsageInMenuBar, hidden: hidden) {
            Image(nsImage: MenuBarGlyph.image(template: true))
                .accessibilityLabel(Text(verbatim: AppIdentity.name))
        } else {
            let items = DisplayModel.menuBarItems(model.store.states, warn: settings.warnThreshold,
                                                  critical: settings.criticalThreshold, now: Date(), hidden: hidden)
            Image(nsImage: Self.makeImage(items))
                .accessibilityLabel(Text(verbatim: Self.spokenUsage(items)))
        }
    }

    private static func spokenUsage(_ items: [MenuBarItem]) -> String {
        guard !items.isEmpty else { return AppIdentity.name }
        let providers = items.map { item in
            let percentages = item.text.split(separator: "/").compactMap(Double.init).map {
                ($0 / 100).formatted(.percent.precision(.fractionLength(0)))
            }
            var label = item.provider.displayName
            if !percentages.isEmpty {
                label += " " + ListFormatter.localizedString(byJoining: percentages)
            }
            if item.isStale {
                label += ", " + String(localized: "stale")
            }
            return label
        }
        return providers.joined(separator: "; ")
    }

    private nonisolated static let dot: CGFloat = 7
    private nonisolated static let dotGap: CGFloat = 3
    private nonisolated static let itemGap: CGFloat = 8
    private nonisolated static let iconSize: CGFloat = 14
    private nonisolated static let iconGap: CGFloat = 4
    private nonisolated static let pillItemGap: CGFloat = 10

    /// Sendable snapshot of one drawn segment (RGB components instead of NSColor).
    private struct Segment: Sendable {
        let dotColor: [CGFloat]?
        let text: String
        let textColor: [CGFloat]?
        var stale = false
        /// Brand icon drawn instead of the dot (floating pill only).
        var icon: CGImage? = nil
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
        return buildImage(segments, leadGap: dotGap, itemGap: itemGap)
    }

    // MARK: - Floating pill (brand icons)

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

    /// Like `makeImage`, but draws a brand icon plus the highest percentage per provider.
    static func makePillImage(_ items: [PillItem]) -> NSImage {
        guard !items.isEmpty else { return makeImage([]) }
        let segments = items.map { item in
            Segment(dotColor: item.provider.rgb, text: item.text,
                    textColor: item.isStale ? nil : item.severity.rgb, stale: item.isStale,
                    icon: icons[item.provider.rawValue])
        }
        return buildImage(segments, leadGap: iconGap, itemGap: pillItemGap)
    }

    nonisolated private static func buildImage(_ segments: [Segment], leadGap: CGFloat, itemGap: CGFloat) -> NSImage {
        let measureFont = makeFont()
        let widths = segments.map { s -> CGFloat in
            let lead: CGFloat = s.icon != nil ? iconSize + leadGap : (s.dotColor == nil ? 0 : dot + leadGap)
            return ceil((s.text as NSString).size(withAttributes: [.font: measureFont]).width) + lead
        }
        let total = widths.reduce(0, +) + itemGap * CGFloat(max(segments.count - 1, 0)) + 4
        let image = NSImage(size: NSSize(width: total, height: 18), flipped: false) { @Sendable rect in
            let font = makeFont()
            var x: CGFloat = 2
            for s in segments {
                if let cg = s.icon, let ctx = NSGraphicsContext.current?.cgContext {
                    ctx.saveGState()
                    ctx.setAlpha(s.stale ? 0.7 : 1)
                    ctx.draw(cg, in: NSRect(x: x, y: rect.midY - iconSize / 2, width: iconSize, height: iconSize))
                    ctx.restoreGState()
                    x += iconSize + leadGap
                } else if let c = s.dotColor {
                    let dotRect = NSRect(x: x, y: rect.midY - dot / 2, width: dot, height: dot)
                    NSColor(srgbRed: c[0], green: c[1], blue: c[2], alpha: 1).setFill()
                    NSBezierPath(ovalIn: dotRect).fill()
                    // 1 pt contrast ring centred 0.75 pt outside the dot edge keeps dots readable on any bar tint.
                    let ring = NSBezierPath(ovalIn: dotRect.insetBy(dx: -0.75, dy: -0.75))
                    ring.lineWidth = 1
                    NSColor.labelColor.setStroke()
                    ring.stroke()
                    x += dot + leadGap
                }
                let color = s.textColor.map { NSColor(srgbRed: $0[0], green: $0[1], blue: $0[2], alpha: 1) }
                    ?? (s.stale ? NSColor.labelColor.withAlphaComponent(0.7) : NSColor.labelColor)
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
        case .claude: Revlimiter.rgb(0xD97757)
        case .codex: Revlimiter.rgb(0x3FB98A)
        case .antigravity: Revlimiter.rgb(0x7B83EB)
        }
    }
}

extension Severity {
    fileprivate var rgb: [CGFloat]? {
        switch self {
        case .normal: nil
        case .warning: Revlimiter.rgb(0xE5A50A)
        case .critical: Revlimiter.rgb(0xE5484D)
        }
    }
}
