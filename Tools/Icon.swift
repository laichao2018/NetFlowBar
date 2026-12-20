import AppKit

let target = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
for dimension in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = dimension * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        let factor = CGFloat(pixels) / 1024
        NSGraphicsContext.current!.cgContext.scaleBy(x: factor, y: factor)
        let square = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824),
                                  xRadius: 193, yRadius: 193)
        let blue = NSColor(srgbRed: 0.09, green: 0.23, blue: 0.78, alpha: 1)
        let sky = NSColor(srgbRed: 0.08, green: 0.69, blue: 1, alpha: 1)
        NSGradient(starting: blue, ending: sky)!.draw(in: square, angle: 65)
        for (x, sign) in [(365.0, -1.0), (659.0, 1.0)] {
            let arrow = NSBezierPath()
            let end = NSPoint(x: x, y: 512 + sign * 203)
            arrow.move(to: NSPoint(x: x, y: 512 - sign * 203))
            arrow.line(to: end)
            arrow.move(to: NSPoint(x: x - 106, y: 512 + sign * 94))
            arrow.line(to: end)
            arrow.line(to: NSPoint(x: x + 106, y: 512 + sign * 94))
            arrow.lineWidth = 75
            arrow.lineJoinStyle = .round
            arrow.lineCapStyle = .round
            NSColor.white.setStroke()
            arrow.stroke()
        }
        NSGraphicsContext.restoreGraphicsState()
        let suffix = scale == 2 ? "@2x" : ""
        let path = target.appendingPathComponent("icon_\(dimension)x\(dimension)\(suffix).png")
        try bitmap.representation(using: .png, properties: [:])!.write(to: path)
    }
}
