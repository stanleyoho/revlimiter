import Foundation
import CoreGraphics

/// Pure position math for the floating pill. AppKit coordinates (origin bottom-left).
/// The pill is anchored by its top-right point so width changes keep the right edge fixed.
public enum PillPlacement {
    public static let margin: CGFloat = 8
    public static let clickSlop: CGFloat = 3

    public static func defaultTopRight(mainVisibleFrame: CGRect) -> CGPoint {
        CGPoint(x: mainVisibleFrame.maxX - margin, y: mainVisibleFrame.maxY - margin)
    }

    /// A saved point is valid when it lies inside or on the edge of any full screen frame (menu bar area included).
    /// Max edges are inclusive because the point is the pill's top-right; comparisons are positive so NaN fails.
    public static func resolvedTopRight(saved: CGPoint?, mainVisibleFrame: CGRect, screenFrames: [CGRect]) -> CGPoint {
        if let saved, screenFrames.contains(where: {
            $0.minX <= saved.x && saved.x <= $0.maxX && $0.minY <= saved.y && saved.y <= $0.maxY
        }) {
            return saved
        }
        return defaultTopRight(mainVisibleFrame: mainVisibleFrame)
    }

    /// Keeps the whole pill inside `screen` (use the full frame so the menu bar strip stays valid).
    public static func clampedTopRight(_ p: CGPoint, size: CGSize, screen: CGRect) -> CGPoint {
        CGPoint(x: min(max(p.x, screen.minX + size.width), screen.maxX),
                y: min(max(p.y, screen.minY + size.height), screen.maxY))
    }

    public static func frame(topRight: CGPoint, size: CGSize) -> CGRect {
        CGRect(x: topRight.x - size.width, y: topRight.y - size.height, width: size.width, height: size.height)
    }

    public static func isClick(from start: CGPoint, to end: CGPoint) -> Bool {
        hypot(end.x - start.x, end.y - start.y) < clickSlop
    }
}
