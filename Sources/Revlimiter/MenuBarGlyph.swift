import AppKit

/// The app icon's RL ligature (R stem + bowl, leg, foot; no arc, grid or tile) drawn at runtime.
/// Geometry is in the icon's 1024-unit, top-left-origin space with the same 10 degree skew.
enum MenuBarGlyph {
    private static let width: CGFloat = 14
    private static let height: CGFloat = 18
    /// Glyph ink spans y 272...740 (stroke width 56 around 300...712) = 468 units; leave 1 pt above and below.
    private static let unitsTall: CGFloat = 468
    private static let inkTop: CGFloat = 272
    /// Horizontal centre of the skewed ink in 1024-unit space: ink spans about 336.7 (stem/foot
    /// bottom-left after skew, less half the stroke) to 682.8 (bowl right extreme, plus half the stroke).
    private static let inkCenterX: CGFloat = 510

    /// Template copy for the menu bar (system tints it).
    @MainActor static let templateImage: NSImage = makeImage(template: true)
    /// White copy for the dark pill background.
    @MainActor static let whiteImage: NSImage = makeImage(template: false)

    @MainActor static func image(template: Bool) -> NSImage { template ? templateImage : whiteImage }

    private static func makeImage(template: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: width, height: height), flipped: false) { @Sendable _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let k = (height - 2) / unitsTall
            let tan10 = tan(10 * CGFloat.pi / 180)
            ctx.saveGState()
            // Icon space (y down) to image space: ink top at 1 pt below the top edge, ink centred horizontally.
            ctx.translateBy(x: width / 2 - inkCenterX * k, y: height - 1 + inkTop * k)
            ctx.scaleBy(x: k, y: -k)
            // Same skew as the icon: translate(tan10 * 512) then skewX(-10 degrees).
            ctx.concatenate(CGAffineTransform(translationX: tan10 * 512, y: 0))
            ctx.concatenate(CGAffineTransform(a: 1, b: 0, c: -tan10, d: 1, tx: 0, ty: 0))

            let path = CGMutablePath()
            // R stem + bowl.
            path.move(to: CGPoint(x: 400, y: 712))
            path.addLine(to: CGPoint(x: 400, y: 300))
            path.addLine(to: CGPoint(x: 515, y: 300))
            let steps = 90
            for i in 0...steps {
                let a = (90 - 180 * CGFloat(i) / CGFloat(steps)) * .pi / 180
                path.addLine(to: CGPoint(x: 515 + 122 * cos(a), y: 422 - 122 * sin(a)))
            }
            path.addLine(to: CGPoint(x: 400, y: 544))
            // Leg.
            path.move(to: CGPoint(x: 498, y: 544))
            path.addLine(to: CGPoint(x: 640, y: 712))
            // Foot, meeting the leg end.
            path.move(to: CGPoint(x: 400, y: 712))
            path.addLine(to: CGPoint(x: 640, y: 712))

            ctx.addPath(path)
            ctx.setStrokeColor(template ? CGColor(gray: 0, alpha: 1) : CGColor(gray: 1, alpha: 1))
            ctx.setLineWidth(56)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.strokePath()
            ctx.restoreGState()
            return true
        }
        image.isTemplate = template
        return image
    }
}
