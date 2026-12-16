import AppKit

func drawClock(edge: Int, url: URL) throws {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: edge, pixelsHigh: edge,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    context.cgContext.scaleBy(x: CGFloat(edge) / 1024, y: CGFloat(edge) / 1024)
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824),
                            xRadius: 188, yRadius: 188)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.25)
    shadow.shadowBlurRadius = 24
    shadow.shadowOffset = NSSize(width: 0, height: -12)
    shadow.set()
    NSColor.black.setFill()
    tile.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting: NSColor(srgbRed: 0.005, green: 0.33, blue: 0.30, alpha: 1),
               ending: NSColor(srgbRed: 0.12, green: 0.74, blue: 0.59, alpha: 1))!
        .draw(in: tile, angle: 80)
    let cream = NSColor(srgbRed: 0.99, green: 1, blue: 0.95, alpha: 1)
    cream.setStroke()
    let dial = NSBezierPath()
    dial.lineWidth = 78
    dial.lineCapStyle = .round
    dial.appendArc(withCenter: NSPoint(x: 512, y: 512), radius: 254,
                   startAngle: 90, endAngle: 0, clockwise: false)
    dial.stroke()
    let hand = NSBezierPath()
    hand.lineWidth = 79
    hand.lineCapStyle = .round
    hand.move(to: NSPoint(x: 512, y: 512))
    hand.line(to: NSPoint(x: 609, y: 609))
    hand.stroke()
    NSColor(srgbRed: 1, green: 0.82, blue: 0.43, alpha: 1).setFill()
    NSBezierPath(ovalIn: NSRect(x: 640, y: 640, width: 104, height: 104)).fill()
    NSGraphicsContext.restoreGraphicsState()
    try rep.representation(using: .png, properties: [:])!.write(to: url)
}

let output = URL(fileURLWithPath: CommandLine.arguments[1])
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let suffix = scale == 2 ? "@2x" : ""
        let file = "icon_\(size)x\(size)\(suffix).png"
        try drawClock(edge: size * scale, url: output.appendingPathComponent(file))
    }
}
