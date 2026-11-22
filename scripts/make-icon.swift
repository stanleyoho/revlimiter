// Renders the Revlimiter app icon into an .iconset directory.
// Usage: swift scripts/make-icon.swift <iconset-dir>
// Each size is drawn natively from the 1024-unit artwork (not downsampled) so
// small sizes keep crisp strokes. Run via scripts/make-icon.sh.
import AppKit

let sizes: [(name: String, px: Int)] = [
    ("icon_16x16", 16), ("icon_16x16@2x", 32),
    ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256),
    ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024),
]

func color(_ hex: UInt32, alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha)
}

func gradient(_ stops: [(CGFloat, CGColor)]) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
               colors: stops.map { $0.1 } as CFArray,
               locations: stops.map { $0.0 })!
}

let padded: CGGradientDrawingOptions = [.drawsBeforeStartLocation, .drawsAfterEndLocation]

// Point at math angle (degrees, 0 = right, 90 = up, CCW positive) in
// top-left canvas coordinates, where y grows downward.
func point(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, _ deg: CGFloat) -> CGPoint {
    let a = deg * .pi / 180
    return CGPoint(x: cx + r * cos(a), y: cy - r * sin(a))
}

// Append an arc as sampled segments (sidesteps addArc's flipped direction).
func addArcPoints(_ path: CGMutablePath, cx: CGFloat, cy: CGFloat, r: CGFloat,
                  from: CGFloat, to: CGFloat, moveFirst: Bool) {
    let steps = max(2, Int(abs(from - to) * 2))
    for i in 0...steps {
        let p = point(cx, cy, r, from + (to - from) * CGFloat(i) / CGFloat(steps))
        if i == 0 && moveFirst { path.move(to: p) } else { path.addLine(to: p) }
    }
}

// Stroke `path` with a gradient: stroke outline becomes the clip, gradient fills it.
func strokeGradient(_ ctx: CGContext, _ path: CGPath, width: CGFloat, join: CGLineJoin,
                    _ g: CGGradient, from: CGPoint, to: CGPoint) {
    ctx.saveGState()
    ctx.addPath(path)
    ctx.setLineWidth(width)
    ctx.setLineCap(.round)
    ctx.setLineJoin(join)
    ctx.replacePathWithStrokedPath()
    ctx.clip()
    ctx.drawLinearGradient(g, start: from, end: to, options: padded)
    ctx.restoreGState()
}

func draw(_ ctx: CGContext, pixels: Int) {
    // Work in 1024-unit, top-left-origin coordinates.
    let s = CGFloat(pixels) / 1024
    ctx.translateBy(x: 0, y: CGFloat(pixels))
    ctx.scaleBy(x: s, y: -s)

    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

    // 1. Tile with synthwave vertical gradient.
    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()
    ctx.drawLinearGradient(
        gradient([(0, color(0x1A0820)), (0.55, color(0x4A0F2A)), (1, color(0x8A1730))]),
        start: CGPoint(x: 0, y: 100), end: CGPoint(x: 0, y: 924), options: padded)

    // 2. Perspective grid: horizon at y=600.
    ctx.setLineWidth(3)
    ctx.setLineCap(.butt)
    for k in 1...11 {
        let y = 600 + CGFloat(k * k) * 7
        ctx.setStrokeColor(color(0xFF4D7A, alpha: 0.15 + CGFloat(k) * 0.04))
        ctx.move(to: CGPoint(x: 100, y: y))
        ctx.addLine(to: CGPoint(x: 924, y: y))
        ctx.strokePath()
    }
    ctx.setStrokeColor(color(0xFF4D7A, alpha: 0.3))
    for x in stride(from: -700, to: 1800, by: 160) {
        ctx.move(to: CGPoint(x: 512, y: 600))
        ctx.addLine(to: CGPoint(x: CGFloat(x), y: 924))
        ctx.strokePath()
    }

    // 3. Horizon glow: radial gradient approximating a disc (r 260) blurred by sigma 60.
    let glowA: CGFloat = 0.35
    let glowStops: [(CGFloat, CGFloat)] = [
        (0, 1), (0.25, 0.98), (0.36, 0.93), (0.45, 0.84), (0.55, 0.69), (0.59, 0.5),
        (0.66, 0.34), (0.73, 0.16), (0.82, 0.06), (0.9, 0.02), (1, 0),
    ]
    ctx.drawRadialGradient(
        gradient(glowStops.map { ($0.0, color(0xFF3B4A, alpha: glowA * $0.1)) }),
        startCenter: CGPoint(x: 512, y: 600), startRadius: 0,
        endCenter: CGPoint(x: 512, y: 600), endRadius: 440, options: [])
    ctx.restoreGState()

    // Letter geometry: the arc ends where its y meets the (scaled, skewed) baseline.
    let tan10 = tan(10 * CGFloat.pi / 180)
    let pivot = CGPoint(x: 560, y: 506), scale: CGFloat = 1.06, arcR: CGFloat = 345
    let baseY = pivot.y + scale * (712 - pivot.y)
    let joinDeg = -asin((baseY - 512) / arcR) * 180 / .pi
    let joinPt = point(512, 512, arcR, joinDeg)
    let footEnd = pivot.x + ((joinPt.x + tan10 * (baseY - 512)) - pivot.x) / scale

    // 4. Comet arc from 205 degrees clockwise to the join, fading in from the left.
    let arc = CGMutablePath()
    addArcPoints(arc, cx: 512, cy: 512, r: arcR, from: 205, to: joinDeg, moveFirst: true)
    strokeGradient(ctx, arc, width: 18, join: .round,
        gradient([(0, color(0xFF7AB0, alpha: 0)), (0.6, color(0xFF7AB0)), (1, color(0xFF3B4A))]),
        from: CGPoint(x: 160, y: 0), to: CGPoint(x: 880, y: 0))

    // 5 + 6. RL ligature with drop shadow, skewed and scaled like the SVG wrap().
    ctx.saveGState()
    ctx.concatenate(CGAffineTransform(translationX: tan10 * 512, y: 0))
    ctx.concatenate(CGAffineTransform(a: 1, b: 0, c: -tan10, d: 1, tx: 0, ty: 0))
    ctx.translateBy(x: pivot.x, y: pivot.y)
    ctx.scaleBy(x: scale, y: scale)
    ctx.translateBy(x: -pivot.x, y: -pivot.y)

    // Shadow offset is in the unflipped base space, so dy goes negative; blur ~ 2 sigma.
    ctx.setShadow(offset: CGSize(width: 0, height: -14 * s), blur: 32 * s,
                  color: color(0x000000, alpha: 0.55))
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    ctx.setShadow(offset: .zero, blur: 0)

    // R stem + bowl, chrome vertical gradient.
    let r = CGMutablePath()
    r.move(to: CGPoint(x: 400, y: 712))
    r.addLine(to: CGPoint(x: 400, y: 300))
    r.addLine(to: CGPoint(x: 515, y: 300))
    addArcPoints(r, cx: 515, cy: 422, r: 122, from: 90, to: -90, moveFirst: false)
    r.addLine(to: CGPoint(x: 400, y: 544))
    strokeGradient(ctx, r, width: 56, join: .round,
        gradient([(0, color(0xFFFFFF)), (0.44, color(0xDFE2E6)), (0.5, color(0x8F96A0)),
                  (0.56, color(0xF1F2F4)), (1, color(0xB4B9C0))]),
        from: CGPoint(x: 0, y: 290), to: CGPoint(x: 0, y: 740))

    // Leg, heat gradient.
    let leg = CGMutablePath()
    leg.move(to: CGPoint(x: 498, y: 544))
    leg.addLine(to: CGPoint(x: 640, y: 712))
    strokeGradient(ctx, leg, width: 50, join: .round,
        gradient([(0, color(0xF2F3F5)), (0.45, color(0xFF7A7E)), (1, color(0xE5484D))]),
        from: CGPoint(x: 500, y: 540), to: CGPoint(x: 660, y: 730))

    // Foot, horizontal gradient reaching the arc end.
    let foot = CGMutablePath()
    foot.move(to: CGPoint(x: 400, y: 712))
    foot.addLine(to: CGPoint(x: footEnd, y: 712))
    strokeGradient(ctx, foot, width: 56, join: .round,
        gradient([(0, color(0xD7DADE)), (0.6, color(0xE9EAEC)), (0.85, color(0xFF7A7E)),
                  (1, color(0xE5484D))]),
        from: CGPoint(x: 380, y: 0), to: CGPoint(x: 840, y: 0))

    ctx.endTransparencyLayer()
    ctx.restoreGState()

    // 7. Inner edge highlight.
    ctx.addPath(CGPath(roundedRect: CGRect(x: 102, y: 102, width: 820, height: 820),
                       cornerWidth: 183, cornerHeight: 183, transform: nil))
    ctx.setStrokeColor(color(0xFFFFFF, alpha: 0.12))
    ctx.setLineWidth(3)
    ctx.strokePath()
}

guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write(Data("usage: make-icon.swift <iconset-dir>\n".utf8))
    exit(2)
}
let outDir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

for (name, px) in sizes {
    // Explicit pixel-sized bitmap: avoids NSImage point/DPI scaling.
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
        let gc = NSGraphicsContext(bitmapImageRep: rep)
    else { fatalError("cannot create bitmap for \(name)") }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = gc
    draw(gc.cgContext, pixels: px)
    NSGraphicsContext.restoreGraphicsState()
    guard let png = rep.representation(using: .png, properties: [:]) else {
        fatalError("png encode failed for \(name)")
    }
    try png.write(to: outDir.appendingPathComponent("\(name).png"))
}
