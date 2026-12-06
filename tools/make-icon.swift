// Draws the app icon in code (no game artwork). build.sh runs it and packs the result with iconutil.
// Usage: make-icon <output .iconset folder>
import AppKit

let out = CommandLine.arguments[1]   // .iconset folder

func draw(size: CGFloat) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    let s = size / 1024
    ctx.scaleBy(x: s, y: s)

    let cyan = NSColor(srgbRed: 0x4F / 255, green: 0xC8 / 255, blue: 1, alpha: 1)

    // Rounded square plate (macOS icon grid: 824 pt box centred in 1024).
    let plate = CGRect(x: 100, y: 100, width: 824, height: 824)
    let platePath = CGPath(roundedRect: plate, cornerWidth: 185, cornerHeight: 185, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 30, color: NSColor.black.withAlphaComponent(0.5).cgColor)
    ctx.addPath(platePath)
    ctx.setFillColor(NSColor.black.cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(platePath)
    ctx.clip()
    let bg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                        colors: [NSColor(srgbRed: 0x14 / 255, green: 0x2A / 255, blue: 0x48 / 255, alpha: 1).cgColor,
                                 NSColor(srgbRed: 0x03 / 255, green: 0x07 / 255, blue: 0x0F / 255, alpha: 1).cgColor] as CFArray,
                        locations: [0, 1])!
    ctx.drawLinearGradient(bg, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    // Faint grid
    ctx.setStrokeColor(cyan.withAlphaComponent(0.07).cgColor)
    ctx.setLineWidth(2)
    for i in stride(from: 100.0, through: 924.0, by: 64.0) {
        ctx.move(to: CGPoint(x: i, y: 100)); ctx.addLine(to: CGPoint(x: i, y: 924))
        ctx.move(to: CGPoint(x: 100, y: i)); ctx.addLine(to: CGPoint(x: 924, y: i))
    }
    ctx.strokePath()
    // Glow behind the emblem
    let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                          colors: [cyan.withAlphaComponent(0.35).cgColor, cyan.withAlphaComponent(0).cgColor] as CFArray,
                          locations: [0, 1])!
    ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 512, y: 512), startRadius: 0,
                           endCenter: CGPoint(x: 512, y: 512), endRadius: 360, options: [])
    ctx.restoreGState()

    // Hexagon
    func hexagon(_ r: CGFloat) -> CGPath {
        let p = CGMutablePath()
        for i in 0..<6 {
            let a = CGFloat.pi / 2 + CGFloat(i) * .pi / 3
            let pt = CGPoint(x: 512 + r * cos(a), y: 512 + r * sin(a))
            i == 0 ? p.move(to: pt) : p.addLine(to: pt)
        }
        p.closeSubpath()
        return p
    }
    ctx.saveGState()
    ctx.addPath(hexagon(270))
    ctx.setFillColor(cyan.withAlphaComponent(0.14).cgColor)
    ctx.fillPath()
    ctx.setShadow(offset: .zero, blur: 28, color: cyan.cgColor)
    ctx.addPath(hexagon(270))
    ctx.setStrokeColor(cyan.cgColor)
    ctx.setLineWidth(22)
    ctx.setLineJoin(.round)
    ctx.strokePath()
    ctx.restoreGState()

    // Double chevron
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 24, color: cyan.cgColor)
    ctx.setStrokeColor(NSColor.white.cgColor)
    ctx.setLineWidth(46)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    for dy in [-70.0, 60.0] {
        ctx.move(to: CGPoint(x: 400, y: 470 + dy))
        ctx.addLine(to: CGPoint(x: 512, y: 582 + dy))
        ctx.addLine(to: CGPoint(x: 624, y: 470 + dy))
    }
    ctx.strokePath()
    ctx.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

try! FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        try! draw(size: CGFloat(base * scale)).write(to: URL(fileURLWithPath: out).appendingPathComponent(name))
    }
}
