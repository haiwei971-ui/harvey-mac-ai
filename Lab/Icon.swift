// Render local vector geometry at each native icon size. No network or fonts.
import AppKit

func ink(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}
func tile(_ pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    ctx.cgContext.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    ctx.cgContext.setAllowsAntialiasing(true)
    let body = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 194, yRadius: 194)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowBlurRadius = 30
    shadow.shadowOffset = NSSize(width: 0, height: -13)
    shadow.shadowColor = ink(0x081532, 0.34)
    shadow.set()
    ink(0x0d2347).setFill()
    body.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(colors: [ink(0x092143), ink(0x274088), ink(0x166d86)])!.draw(in: body, angle: 55)
    ink(0xffffff, 0.30).setStroke()
    body.lineWidth = 5
    body.stroke()
    let path = NSBezierPath()
    for (x, y, width, height) in [(190,438,54,148),(286,258,94,508),(644,258,94,508),(780,438,54,148)] {
        let rect = NSRect(x: CGFloat(x), y: CGFloat(y), width: CGFloat(width), height: CGFloat(height))
        path.append(NSBezierPath(roundedRect: rect, xRadius: rect.width / 2, yRadius: rect.width / 2))
    }
    NSGradient(colors: [ink(0x65dbee), ink(0xf5fbff)])!.draw(in: path, angle: 75)
    let bridge = NSBezierPath()
    bridge.move(to: NSPoint(x: 341, y: 512))
    for p in [(423,512),(478,610),(550,414),(602,512),(682,512)] {
        bridge.line(to: NSPoint(x: CGFloat(p.0), y: CGFloat(p.1)))
    }
    bridge.lineCapStyle = .round
    bridge.lineJoinStyle = .round
    bridge.lineWidth = 53
    ink(0x76ffe3).setStroke()
    bridge.stroke()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let dest = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: dest, withIntermediateDirectories: false)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
        try tile(size * scale).write(to: dest.appendingPathComponent(name))
    }
}
