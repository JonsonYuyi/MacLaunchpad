// SPDX-License-Identifier: GPL-3.0-only
import AppKit

// Draw every scale from geometry. Colors are listed in reading order, top left first.
let keys: [(Int, Int)] = [
    (0x9cf871, 0x00b51e), (0xffdf44, 0xf8a20a), (0xffb119, 0xec651c),
    (0xff4932, 0xb6050b), (0xdbeef3, 0x777a7c), (0xfb2455, 0xfb5368),
    (0xce6af7, 0x7420b0), (0x14e0ff, 0x2154ee), (0x69e8de, 0x00be88)
]

func color(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

// A long, smooth transition from each straight edge into the next corner.
func face(_ rect: CGRect, corner: CGFloat) -> NSBezierPath {
    let path = NSBezierPath()
    let radius = rect.width * corner
    let handle = radius * 0.29
    let (x, y, u, v) = (rect.minX, rect.minY, rect.maxX, rect.maxY)
    path.move(to: .init(x: x + radius, y: y))
    path.line(to: .init(x: u - radius, y: y))
    path.curve(to: .init(x: u, y: y + radius), controlPoint1: .init(x: u - handle, y: y), controlPoint2: .init(x: u, y: y + handle))
    path.line(to: .init(x: u, y: v - radius))
    path.curve(to: .init(x: u - radius, y: v), controlPoint1: .init(x: u, y: v - handle), controlPoint2: .init(x: u - handle, y: v))
    path.line(to: .init(x: x + radius, y: v))
    path.curve(to: .init(x: x, y: v - radius), controlPoint1: .init(x: x + handle, y: v), controlPoint2: .init(x: x, y: v - handle))
    path.line(to: .init(x: x, y: y + radius))
    path.curve(to: .init(x: x + radius, y: y), controlPoint1: .init(x: x, y: y + handle), controlPoint2: .init(x: x + handle, y: y))
    path.close()
    return path
}

// macOS 27 frames the installed .icns itself. The web preview has no system frame.
enum IconStyle: String {
    case dock, standalone

    var pitch: CGFloat { self == .dock ? 288 : 200 }
    var tileSize: CGFloat { self == .dock ? 208 : 146 }
}

func drawIcon(_ pixels: Int, style: IconStyle) -> NSBitmapImageRep {
    let result = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                 bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                 colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    let context = NSGraphicsContext(bitmapImageRep: result)!
    NSGraphicsContext.current = context
    let cg = context.cgContext
    cg.clear(CGRect(x: 0, y: 0, width: pixels, height: pixels))
    let unit = CGFloat(pixels) / 1024

    // Shadow dimensions use device pixels. Isolate each face so translucent material
    // picks up the Dock background without stacking several opaque fills.
    func paint(_ path: NSBezierPath, top: NSColor, bottom: NSColor, drop: CGFloat, blur: CGFloat, opacity: CGFloat) {
        cg.saveGState()
        cg.setShadow(offset: CGSize(width: 0, height: -drop * unit), blur: blur * unit,
                     color: NSColor.black.withAlphaComponent(opacity).cgColor)
        cg.beginTransparencyLayer(auxiliaryInfo: nil)
        NSGradient(starting: top, ending: bottom)!.draw(in: path, angle: -90)
        cg.endTransparencyLayer()
        cg.restoreGState()
    }

    if style == .standalone {
        let plate = face(CGRect(x: 100 * unit, y: 100 * unit, width: 824 * unit, height: 824 * unit), corner: 0.31)
        paint(plate, top: color(0xf9fbff, 0.71), bottom: color(0xeff2f6, 0.71), drop: 12, blur: 15, opacity: 0.23)
    }

    // At a 128 px render the system frame is about 104 px wide.
    // Leave room for its scaling so the three columns span about 68 px.
    let step = (style.pitch * unit).rounded()
    let side = pixels <= 32 ? (style.tileSize * unit).rounded() : style.tileSize * unit
    for (index, key) in keys.enumerated() {
        let x = CGFloat(pixels) / 2 + CGFloat(index % 3 - 1) * step
        let y = CGFloat(pixels) / 2 + CGFloat(1 - index / 3) * step
        let tile = face(CGRect(x: x - side / 2, y: y - side / 2, width: side, height: side), corner: 0.25)
        paint(tile, top: color(key.0), bottom: color(key.1), drop: 9, blur: 8, opacity: 0.40)
        if pixels >= 64 {
            cg.saveGState()
            tile.addClip()
            // A narrow upper glint and lower edge retain contrast at Dock sizes.
            tile.lineWidth = 7 * unit
            cg.saveGState()
            cg.translateBy(x: 0, y: 3 * unit)
            NSColor.black.withAlphaComponent(0.14).setStroke()
            tile.stroke()
            cg.restoreGState()
            cg.translateBy(x: 0, y: -2 * unit)
            NSColor.white.withAlphaComponent(0.28).setStroke()
            tile.stroke()
            cg.restoreGState()
        }
    }
    return result
}

guard CommandLine.arguments.count == 3, let style = IconStyle(rawValue: CommandLine.arguments[2]) else {
    fputs("Usage: swift Tools/Icon.swift OUTPUT.iconset dock|standalone\n", stderr)
    exit(2)
}
let directory = URL(fileURLWithPath: CommandLine.arguments[1])
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let bitmap = drawIcon(points * scale, style: style)
        let name = "icon_\(points)x\(points)" + (scale == 2 ? "@2x" : "") + ".png"
        try bitmap.representation(using: .png, properties: [:])!.write(to: directory.appendingPathComponent(name))
    }
}
