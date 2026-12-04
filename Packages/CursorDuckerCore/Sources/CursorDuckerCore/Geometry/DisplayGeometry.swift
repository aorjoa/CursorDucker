import CoreGraphics
import Foundation

public struct DisplayDescriptor: Equatable, Hashable, Sendable {
    public let id: UInt32
    /// Frame in global AppKit screen coordinates (bottom-left of primary display is origin;
    /// monitors above or left of primary may have negative coordinates).
    public let frame: CGRect
    public let backingScaleFactor: CGFloat

    public init(id: UInt32, frame: CGRect, backingScaleFactor: CGFloat = 2.0) {
        self.id = id
        self.frame = frame
        self.backingScaleFactor = max(backingScaleFactor, 1.0)
    }
}

public enum DisplayGeometry {
    /// Finds the display containing `point` in global AppKit screen coordinates.
    /// Unlike `CGRect.contains` (which excludes `maxX` and `maxY`), boundary points
    /// on the top/right edges of a display are included so corners never lose tracking.
    public static func activeDisplay(
        containing point: CGPoint,
        in displays: [DisplayDescriptor]
    ) -> DisplayDescriptor? {
        guard !displays.isEmpty else { return nil }

        // 1. Standard half-open interior check first so shared borders resolve deterministically.
        if let exact = displays.first(where: { $0.frame.contains(point) }) {
            return exact
        }

        // 2. Inclusive boundary check (covers right/top screen corners where x == maxX or y == maxY).
        if let boundary = displays.first(where: {
            point.x >= $0.frame.minX &&
            point.x <= $0.frame.maxX &&
            point.y >= $0.frame.minY &&
            point.y <= $0.frame.maxY
        }) {
            return boundary
        }

        // 3. Fallback: nearest display by squared Euclidean distance to clamped frame point.
        return displays.min { lhs, rhs in
            squaredDistance(from: point, to: lhs.frame) < squaredDistance(from: point, to: rhs.frame)
        }
    }

    /// Converts a global AppKit pointer location into the display overlay window's local bounds.
    public static func localPoint(
        fromGlobal point: CGPoint,
        in display: DisplayDescriptor
    ) -> CGPoint {
        CGPoint(
            x: point.x - display.frame.origin.x,
            y: point.y - display.frame.origin.y
        )
    }

    /// Converts a display-local point back to global AppKit coordinates.
    public static func globalPoint(
        fromLocal point: CGPoint,
        in display: DisplayDescriptor
    ) -> CGPoint {
        CGPoint(
            x: point.x + display.frame.origin.x,
            y: point.y + display.frame.origin.y
        )
    }

    /// Aligns a coordinate value to the display's backing pixel grid while staying within ≤ 0.5 pt.
    public static func pixelAligned(_ value: CGFloat, scale: CGFloat) -> CGFloat {
        let effectiveScale = max(scale, 1.0)
        return (value * effectiveScale).rounded() / effectiveScale
    }

    /// Computes a crop rectangle in top-left-origin pixel coordinates (used by ScreenCaptureKit)
    /// centered around a bottom-left-origin AppKit local point.
    public static func captureCropRect(
        centerLocalPoint: CGPoint,
        displaySize: CGSize,
        lensDiameter: CGFloat,
        zoomFactor: CGFloat
    ) -> CGRect {
        let safeZoom = max(zoomFactor, 1.0)
        let cropWidth = min(displaySize.width, lensDiameter / safeZoom)
        let cropHeight = min(displaySize.height, lensDiameter / safeZoom)
        // Flip Y from AppKit bottom-left origin to CGImage/ScreenCaptureKit top-left origin.
        let topLeftCenterY = displaySize.height - centerLocalPoint.y
        let rawX = centerLocalPoint.x - cropWidth / 2.0
        let rawY = topLeftCenterY - cropHeight / 2.0
        let clampedX = min(max(rawX, 0), max(0, displaySize.width - cropWidth))
        let clampedY = min(max(rawY, 0), max(0, displaySize.height - cropHeight))
        return CGRect(x: clampedX, y: clampedY, width: cropWidth, height: cropHeight)
    }

    private static func squaredDistance(from point: CGPoint, to rect: CGRect) -> CGFloat {
        let clampedX = min(max(point.x, rect.minX), rect.maxX)
        let clampedY = min(max(point.y, rect.minY), rect.maxY)
        let dx = point.x - clampedX
        let dy = point.y - clampedY
        return dx * dx + dy * dy
    }
}
