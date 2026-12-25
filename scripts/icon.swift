// Draws Manette's icon: the three red bars of its logo (site/static/icon.svg) on a near-black tile.
//
// Usage: scripts/icon.sh (writes resources/AppIcon.icns)

import AppKit

/// A colour as the website writes it, in sRGB.
func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255, blue: CGFloat(hex & 0xff) / 255, alpha: alpha)
}

/// Fills what the context is clipped to, from the top of `area` to its bottom.
func fill(_ context: CGContext, _ area: CGRect, from top: CGColor, to bottom: CGColor) {
    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [top, bottom] as CFArray, locations: [0, 1])!
    context.drawLinearGradient(gradient, start: CGPoint(x: area.midX, y: area.maxY), end: CGPoint(x: area.midX, y: area.minY), options: [])
}

/// Apple's grid, in the icon's 1024 points: the tile takes 824 of them.
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
let corner: CGFloat = 185
let rim: CGFloat = 7

/// The logo's bars in its own units, 88 wide and 100 high: where each starts, and its height.
let bars: [(x: CGFloat, height: CGFloat)] = [(0, 49), (33, 100), (66, 69)]
let barWidth: CGFloat = 22
let scale: CGFloat = 4.5
let logo = CGRect(x: tile.midX - 44 * scale, y: tile.midY - 50 * scale, width: 88 * scale, height: 100 * scale)

/// The icon at `size` pixels.
func icon(size: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
    let pixels = CGFloat(size) / 1024
    context.scaleBy(x: pixels, y: pixels)

    // The tile's shadow. Quartz takes it in pixels, whatever the scale of the context.
    let shape = CGPath(roundedRect: tile, cornerWidth: corner, cornerHeight: corner, transform: nil)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10 * pixels), blur: 24 * pixels, color: rgb(0x000000, 0.3))
    context.addPath(shape)
    context.setFillColor(rgb(0x0b0a0a))
    context.fillPath()
    context.restoreGState()

    // The rim, for the tile to stand out on a dark Dock, and the face inside it.
    let inside = CGPath(roundedRect: tile.insetBy(dx: rim, dy: rim), cornerWidth: corner - rim, cornerHeight: corner - rim, transform: nil)
    for (path, top, bottom) in [(shape, rgb(0x5a4a4d), rgb(0x241d1e)), (inside, rgb(0x211b1c), rgb(0x0b0a0a))] {
        context.saveGState()
        context.addPath(path)
        context.clip()
        fill(context, tile, from: top, to: bottom)
        context.restoreGState()
    }

    for bar in bars {
        let place = CGRect(x: logo.minX + bar.x * scale, y: logo.minY, width: barWidth * scale, height: bar.height * scale)
        context.addPath(CGPath(roundedRect: place, cornerWidth: place.width / 2, cornerHeight: place.width / 2, transform: nil))
    }
    context.setFillColor(rgb(0xe62b46))
    context.fillPath()
    return rep.representation(using: .png, properties: [:])!
}

let iconset = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    for factor in [1, 2] {
        let name = "icon_\(base)x\(base)\(factor == 2 ? "@2x" : "").png"
        try icon(size: base * factor).write(to: iconset.appendingPathComponent(name))
    }
}
