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

let silver = color(0xE8EAED)
let silverArc = color(0xE8EAED, alpha: 0.85)
let red = color(0xE5484D)

// Point at visual math angle (degrees, 0 = right, 90 = up, CCW positive) in
// top-left canvas coordinates, where y grows downward.
func point(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, _ deg: CGFloat) -> CGPoint {
    let a = deg * .pi / 180
    return CGPoint(x: cx + r * cos(a), y: cy - r * sin(a))
}

// Stroke an arc as sampled line segments; sidesteps addArc's direction flip
// caused by the flipped y-axis.
func strokeArc(_ ctx: CGContext, cx: CGFloat, cy: CGFloat, r: CGFloat,
               from: CGFloat, to: CGFloat, width: CGFloat, color: CGColor) {
    let steps = max(2, Int(abs(from - to)))
    ctx.beginPath()
    for i in 0...steps {
        let d = from + (to - from) * CGFloat(i) / CGFloat(steps)
        let p = point(cx, cy, r, d)
        if i == 0 { ctx.move(to: p) } else { ctx.addLine(to: p) }
    }
    ctx.setStrokeColor(color)
    ctx.setLineWidth(width)
    ctx.setLineCap(.butt)
    ctx.strokePath()
}

func draw(_ ctx: CGContext, pixels: Int) {
    // Work in 1024-unit, top-left-origin coordinates.
    let s = CGFloat(pixels) / 1024
    ctx.translateBy(x: 0, y: CGFloat(pixels))
    ctx.scaleBy(x: s, y: -s)

    // Tile with vertical gradient.
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    ctx.saveGState()
    ctx.addPath(CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil))
    ctx.clip()
    let gradient = CGGradient(
        colorsSpace: CGColorSpaceCreateDeviceRGB(),
        colors: [color(0x2B2F36), color(0x14161A)] as CFArray,
        locations: [0, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 100),
                           end: CGPoint(x: 0, y: 924), options: [])
    ctx.restoreGState()

    let cx: CGFloat = 512, cy: CGFloat = 470, radius: CGFloat = 300

    // Arc: grey up to the red zone, red zone from 30 to -30 degrees.
    strokeArc(ctx, cx: cx, cy: cy, r: radius, from: 210, to: 30, width: 28, color: silverArc)
    strokeArc(ctx, cx: cx, cy: cy, r: radius, from: 30, to: -30, width: 28, color: red)

    // 9 major ticks, just inside the arc's inner edge.
    let inner = radius - 14 - 8
    for i in 0..<9 {
        let deg = CGFloat(210 - 30 * i)
        ctx.beginPath()
        ctx.move(to: point(cx, cy, inner - 46, deg))
        ctx.addLine(to: point(cx, cy, inner, deg))
        ctx.setStrokeColor(deg <= 30 ? red : silverArc)
        ctx.setLineWidth(12)
        ctx.setLineCap(.butt)
        ctx.strokePath()
    }

    // Tapered needle (width 22 at the hub, 6 at the tip) pointing at 10 degrees.
    let needle: CGFloat = 10
    let dir = needle * .pi / 180
    let nx = -sin(dir), ny = -cos(dir) // unit normal in top-left coordinates
    let tip = point(cx, cy, 270, needle)
    ctx.beginPath()
    ctx.move(to: CGPoint(x: cx + nx * 11, y: cy + ny * 11))
    ctx.addLine(to: CGPoint(x: tip.x + nx * 3, y: tip.y + ny * 3))
    ctx.addLine(to: CGPoint(x: tip.x - nx * 3, y: tip.y - ny * 3))
    ctx.addLine(to: CGPoint(x: cx - nx * 11, y: cy - ny * 11))
    ctx.closePath()
    ctx.setFillColor(red)
    ctx.fillPath()

    // Hub.
    ctx.setFillColor(silver)
    ctx.fillEllipse(in: CGRect(x: cx - 34, y: cy - 34, width: 68, height: 68))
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
