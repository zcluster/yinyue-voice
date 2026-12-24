import AppKit

let dir = URL(fileURLWithPath: CommandLine.arguments[1])
for base in [16, 32, 128, 256, 512] {
    for factor in [1, 2] {
        let n = base * factor
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let ctx = NSGraphicsContext(bitmapImageRep: bitmap)!
        NSGraphicsContext.current = ctx
        ctx.cgContext.scaleBy(x: CGFloat(n)/1024, y: CGFloat(n)/1024)
        let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 190, yRadius: 190)
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.26)
        shadow.shadowBlurRadius = 24
        shadow.shadowOffset = NSSize(width: 0, height: -16)
        NSGraphicsContext.saveGraphicsState()
        shadow.set()
        NSColor.black.setFill()
        tile.fill()
        NSGraphicsContext.restoreGraphicsState()
        let sky = NSGradient(colors: [NSColor(srgbRed: 0.46, green: 0.42, blue: 0.9, alpha: 1),
                                     NSColor(srgbRed: 0.23, green: 0.25, blue: 0.59, alpha: 1),
                                     NSColor(srgbRed: 0.09, green: 0.13, blue: 0.32, alpha: 1)])!
        sky.draw(in: tile, angle: 72)
        NSColor.white.withAlphaComponent(0.22).setStroke()
        tile.lineWidth = 4
        tile.stroke()
        let moon = NSBezierPath()
        moon.move(to: CGPoint(x: 484, y: 790))
        moon.curve(to: CGPoint(x: 230, y: 513), controlPoint1: CGPoint(x: 343, y: 778), controlPoint2: CGPoint(x: 230, y: 657))
        moon.curve(to: CGPoint(x: 510, y: 233), controlPoint1: CGPoint(x: 230, y: 358), controlPoint2: CGPoint(x: 355, y: 233))
        moon.curve(to: CGPoint(x: 780, y: 430), controlPoint1: CGPoint(x: 641, y: 233), controlPoint2: CGPoint(x: 743, y: 314))
        moon.curve(to: CGPoint(x: 484, y: 790), controlPoint1: CGPoint(x: 508, y: 283), controlPoint2: CGPoint(x: 301, y: 605))
        moon.close()
        NSGradient(starting: .init(srgbRed: 0.80, green: 0.9, blue: 1, alpha: 1), ending: .white)!.draw(in: moon, angle: 90)
        NSColor(srgbRed: 1, green: 0.91, blue: 0.72, alpha: 1).setFill()
        for (i, l) in [65, 138, 245, 175, 90].enumerated() {
            NSBezierPath(roundedRect: NSRect(x: 488 + i * 67, y: 595 - l / 2, width: 41, height: l), xRadius: 21, yRadius: 21).fill()
        }
        ctx.flushGraphics()
        NSGraphicsContext.current = nil
        let url = dir.appendingPathComponent("icon_\(base)x\(base)" + (factor == 2 ? "@2x" : "") + ".png")
        try bitmap.representation(using: .png, properties: [:])!.write(to: url)
    }
}
