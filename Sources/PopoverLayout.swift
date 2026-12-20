import Foundation
import CoreGraphics

// Screen coordinates increase upward. Keep the popover clear of both the
// status item and the usable screen edge, including auto-hidden menu bars.
enum PopoverLayout {
    static let gap: CGFloat = 8

    static func top(button: CGRect, screen: CGRect, visible: CGRect,
                    safeTop: CGFloat, menuHeight: CGFloat) -> CGFloat {
        let limit = min(visible.maxY, screen.maxY - max(safeTop, menuHeight))
        return floor(min(button.minY, limit) - gap)
    }

    // Extend only the lower edge so the anchor still intersects the button.
    static func anchor(bounds: CGRect, flipped: Bool, clearance: CGFloat) -> CGRect {
        var rect = bounds
        let amount = ceil(max(0, clearance))
        if !flipped { rect.origin.y -= amount }
        rect.size.height += amount
        return rect
    }
}
