import AppKit

// A template lets the system choose the foreground on light/dark menu bars.
enum StatusArtwork {
    static func image(_ rate: Rate?, single: Bool, height: CGFloat) -> NSImage {
        let tall = height >= 26
        let rowHeight: CGFloat = single ? 18 : (tall ? 12 : 11)
        let width: CGFloat = single ? 157 : 72
        let fontSize: CGFloat = single ? 12 : (tall ? 11.5 : 10.5)
        let size = NSSize(width: width, height: single ? rowHeight : rowHeight * 2)
        let rows = [RateText(rate?.down), RateText(rate?.up)]
        let result = NSImage(size: size, flipped: false) { _ in
            let font = NSFont.monospacedDigitSystemFont(ofSize: fontSize, weight: .medium)
            let unit = NSFont.systemFont(ofSize: fontSize - 0.5, weight: .medium)
            func draw(_ value: String, right: CGFloat, middle: CGFloat, type: NSFont) {
                let a: [NSAttributedString.Key: Any] = [.font: type, .foregroundColor: NSColor.black]
                var rect = (value as NSString).size(withAttributes: a)
                let x = right - rect.width
                rect.height = ceil(rect.height)
                (value as NSString).draw(at: NSPoint(x: x, y: floor(middle - rect.height / 2)), withAttributes: a)
            }
            for (i, text) in rows.enumerated() {
                let x = single ? CGFloat(i) * 82 : 0
                let y = (single || i == 1) ? rowHeight / 2 : rowHeight * 1.5
                let s: CGFloat = i == 0 ? -1 : 1
                let arrow = NSBezierPath()
                arrow.lineCapStyle = .round
                arrow.lineJoinStyle = .round
                arrow.lineWidth = single ? 1.45 : 1.3
                let tip = NSPoint(x: x + 5, y: y + s * 3.5)
                arrow.move(to: NSPoint(x: x + 5, y: y - s * 3.5))
                arrow.line(to: tip)
                arrow.move(to: NSPoint(x: x + 2, y: y + s * 0.45))
                arrow.line(to: tip)
                arrow.line(to: NSPoint(x: x + 8, y: y + s * 0.45))
                NSColor.black.setStroke()
                arrow.stroke()
                draw(text.value, right: x + (single ? 43 : 40), middle: y, type: font)
                draw(text.unit, right: x + (single ? 74 : 71), middle: y, type: unit)
            }
            return true
        }
        result.isTemplate = true
        return result
    }
}
