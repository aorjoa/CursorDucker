import CoreGraphics
import Foundation

public enum AnnotationGeometry: Codable, Equatable, Sendable {
    case freehand(points: [CGPoint])
    case highlighter(points: [CGPoint])
    case arrow(start: CGPoint, end: CGPoint)
    case rectangle(rect: CGRect, filled: Bool)
    case ellipse(rect: CGRect, filled: Bool)
    case text(origin: CGPoint, content: String, fontName: String, fontSize: CGFloat)
}

public struct AnnotationItem: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var geometry: AnnotationGeometry
    public var color: RGBAColor
    public var secondaryGradientColor: RGBAColor?
    public var lineWidth: CGFloat
    public var opacity: Double
    public var createdAt: TimeInterval
    /// If non-nil, the item automatically fades and removes itself after this timestamp.
    public var expiresAt: TimeInterval?

    public init(
        id: UUID = UUID(),
        geometry: AnnotationGeometry,
        color: RGBAColor,
        secondaryGradientColor: RGBAColor? = nil,
        lineWidth: CGFloat = 5,
        opacity: Double = 1.0,
        createdAt: TimeInterval = 0,
        expiresAt: TimeInterval? = nil
    ) {
        self.id = id
        self.geometry = geometry
        self.color = color
        self.secondaryGradientColor = secondaryGradientColor
        self.lineWidth = lineWidth
        self.opacity = opacity
        self.createdAt = createdAt
        self.expiresAt = expiresAt
    }

    public var boundingBox: CGRect {
        switch geometry {
        case .freehand(let points), .highlighter(let points):
            guard let first = points.first else { return .zero }
            var minX = first.x
            var maxX = first.x
            var minY = first.y
            var maxY = first.y
            for p in points.dropFirst() {
                minX = min(minX, p.x)
                maxX = max(maxX, p.x)
                minY = min(minY, p.y)
                maxY = max(maxY, p.y)
            }
            let pad = max(lineWidth, 6)
            return CGRect(x: minX - pad, y: minY - pad, width: (maxX - minX) + pad * 2, height: (maxY - minY) + pad * 2)

        case .arrow(let start, let end):
            let minX = min(start.x, end.x)
            let maxX = max(start.x, end.x)
            let minY = min(start.y, end.y)
            let maxY = max(start.y, end.y)
            let pad = max(lineWidth * 2.5, 12)
            return CGRect(x: minX - pad, y: minY - pad, width: (maxX - minX) + pad * 2, height: (maxY - minY) + pad * 2)

        case .rectangle(let rect, _), .ellipse(let rect, _):
            let standardized = rect.standardized
            let pad = max(lineWidth / 2.0, 4)
            return standardized.insetBy(dx: -pad, dy: -pad)

        case .text(let origin, let content, _, let fontSize):
            let lines = max(content.split(separator: "\n", omittingEmptySubsequences: false).count, 1)
            let longestLine = max(content.split(separator: "\n").map(\.count).max() ?? 4, 4)
            let width = max(CGFloat(longestLine) * fontSize * 0.62, 60)
            let height = CGFloat(lines) * fontSize * 1.32
            return CGRect(x: origin.x, y: origin.y, width: width, height: height)
        }
    }

    public func translated(by delta: CGSize) -> AnnotationItem {
        var copy = self
        switch copy.geometry {
        case .freehand(let points):
            copy.geometry = .freehand(points: points.map { CGPoint(x: $0.x + delta.width, y: $0.y + delta.height) })
        case .highlighter(let points):
            copy.geometry = .highlighter(points: points.map { CGPoint(x: $0.x + delta.width, y: $0.y + delta.height) })
        case .arrow(let start, let end):
            copy.geometry = .arrow(
                start: CGPoint(x: start.x + delta.width, y: start.y + delta.height),
                end: CGPoint(x: end.x + delta.width, y: end.y + delta.height)
            )
        case .rectangle(let rect, let filled):
            copy.geometry = .rectangle(rect: rect.offsetBy(dx: delta.width, dy: delta.height), filled: filled)
        case .ellipse(let rect, let filled):
            copy.geometry = .ellipse(rect: rect.offsetBy(dx: delta.width, dy: delta.height), filled: filled)
        case .text(let origin, let content, let fontName, let fontSize):
            copy.geometry = .text(
                origin: CGPoint(x: origin.x + delta.width, y: origin.y + delta.height),
                content: content,
                fontName: fontName,
                fontSize: fontSize
            )
        }
        return copy
    }

    public func hitTest(point: CGPoint, tolerance: CGFloat = 10) -> Bool {
        let hitTolerance = max(tolerance, lineWidth * 0.75)
        switch geometry {
        case .freehand(let points), .highlighter(let points):
            guard !points.isEmpty else { return false }
            if points.count == 1 {
                return hypot(point.x - points[0].x, point.y - points[0].y) <= hitTolerance
            }
            for idx in 0..<(points.count - 1) {
                if Self.distanceFromPoint(point, toSegment: points[idx], points[idx + 1]) <= hitTolerance {
                    return true
                }
            }
            return false

        case .arrow(let start, let end):
            return Self.distanceFromPoint(point, toSegment: start, end) <= max(hitTolerance, 12)

        case .rectangle(let rect, let filled):
            let s = rect.standardized
            if filled {
                return s.insetBy(dx: -hitTolerance, dy: -hitTolerance).contains(point)
            }
            let outer = s.insetBy(dx: -hitTolerance, dy: -hitTolerance)
            let inner = s.insetBy(dx: hitTolerance, dy: hitTolerance)
            return outer.contains(point) && (!inner.isEmpty ? !inner.contains(point) : true)

        case .ellipse(let rect, let filled):
            let s = rect.standardized
            guard s.width > 0, s.height > 0 else { return false }
            let rx = s.width / 2.0
            let ry = s.height / 2.0
            let cx = s.midX
            let cy = s.midY
            let nx = (point.x - cx) / max(rx, 1)
            let ny = (point.y - cy) / max(ry, 1)
            let normDist = sqrt(nx * nx + ny * ny)
            if filled {
                return normDist <= 1.0 + hitTolerance / max(min(rx, ry), 1)
            }
            let margin = hitTolerance / max(min(rx, ry), 1)
            return abs(normDist - 1.0) <= margin

        case .text:
            return boundingBox.insetBy(dx: -6, dy: -6).contains(point)
        }
    }

    public static func distanceFromPoint(_ p: CGPoint, toSegment a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = b.x - a.x
        let dy = b.y - a.y
        let lenSq = dx * dx + dy * dy
        if lenSq <= 0.0001 {
            return hypot(p.x - a.x, p.y - a.y)
        }
        let t = min(max(((p.x - a.x) * dx + (p.y - a.y) * dy) / lenSq, 0), 1)
        let proj = CGPoint(x: a.x + t * dx, y: a.y + t * dy)
        return hypot(p.x - proj.x, p.y - proj.y)
    }
}

public enum ShapeConstraint {
    /// Constrains an endpoint to 45° increments (horizontal, vertical, diagonal) when `shiftPressed` is true.
    public static func constrainedLineEnd(from start: CGPoint, to end: CGPoint, shiftPressed: Bool) -> CGPoint {
        guard shiftPressed else { return end }
        let dx = end.x - start.x
        let dy = end.y - start.y
        let distance = hypot(dx, dy)
        guard distance > 0.001 else { return end }
        let angle = atan2(dy, dx)
        let step = CGFloat.pi / 4.0
        let snappedAngle = (angle / step).rounded() * step
        return CGPoint(
            x: start.x + cos(snappedAngle) * distance,
            y: start.y + sin(snappedAngle) * distance
        )
    }

    /// Constrains a bounding rectangle to a perfect square (for square/circle) when `shiftPressed` is true.
    public static func constrainedRect(from start: CGPoint, to end: CGPoint, shiftPressed: Bool) -> CGRect {
        let dx = end.x - start.x
        let dy = end.y - start.y
        if !shiftPressed {
            return CGRect(x: start.x, y: start.y, width: dx, height: dy).standardized
        }
        let side = max(abs(dx), abs(dy))
        let signedX: CGFloat = dx >= 0 ? side : -side
        let signedY: CGFloat = dy >= 0 ? side : -side
        return CGRect(x: start.x, y: start.y, width: signedX, height: signedY).standardized
    }

    /// Computes the focused screen region rectangle for Trackpad Tablet mode, matching the
    /// physical trackpad's aspect ratio (~1.6:1) and clamped cleanly inside `bounds`.
    public static func tabletRegionRect(
        in bounds: CGRect,
        center: CGPoint? = nil,
        scale: CGFloat = 0.45,
        aspectRatio: CGFloat = 1.6,
        margin: CGFloat = 24
    ) -> CGRect {
        let clampedScale = min(max(scale, 0.25), 0.85)
        let maxW = max(bounds.width - margin * 2, 120)
        let maxH = max(bounds.height - margin * 2, 80)

        var width = min(bounds.width * clampedScale, maxW)
        var height = width / max(aspectRatio, 0.5)
        if height > maxH {
            height = maxH
            width = min(height * aspectRatio, maxW)
        }

        let targetCenter = center ?? CGPoint(x: bounds.midX, y: bounds.midY)
        let rawX = targetCenter.x - width / 2.0
        let rawY = targetCenter.y - height / 2.0
        let clampedX = min(max(rawX, bounds.minX + margin), max(bounds.minX + margin, bounds.maxX - margin - width))
        let clampedY = min(max(rawY, bounds.minY + margin), max(bounds.minY + margin, bounds.maxY - margin - height))
        return CGRect(x: clampedX, y: clampedY, width: width, height: height)
    }

    /// Maps a normalized MacBook/Magic Trackpad touch coordinate (`0...1` in both axes,
    /// bottom-left origin) into `targetRect` with an optional safe edge margin so edges
    /// are effortlessly reachable without bumping into the physical trackpad bezel.
    public static func tabletSurfacePoint(
        normalizedTouch: CGPoint,
        in targetRect: CGRect,
        edgeInsetRatio: CGFloat = 0.04
    ) -> CGPoint {
        let inset = min(max(edgeInsetRatio, 0), 0.2)
        let span = max(1.0 - inset * 2.0, 0.1)
        let normX = min(max((normalizedTouch.x - inset) / span, 0.0), 1.0)
        let normY = min(max((normalizedTouch.y - inset) / span, 0.0), 1.0)
        return CGPoint(
            x: targetRect.minX + normX * targetRect.width,
            y: targetRect.minY + normY * targetRect.height
        )
    }
}
