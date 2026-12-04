import AppKit
import CoreGraphics
import CursorDuckerCore

/// Shared CoreGraphics renderer used by both the live `AnnotationCanvasView` and
/// `ScreenshotExporter` so live strokes and saved/copied screenshots match identically.
public enum AnnotationRenderer {
    public static func draw(
        items: [AnnotationItem],
        inProgressItem: AnnotationItem?,
        selectedIDs: Set<UUID>,
        marqueeRect: CGRect?,
        whiteboardEnabled: Bool,
        whiteboardColor: RGBAColor,
        in context: CGContext,
        bounds: CGRect,
        now: TimeInterval,
        showSelectionChrome: Bool = true
    ) {
        context.saveGState()
        defer { context.restoreGState() }

        if whiteboardEnabled {
            context.setFillColor(whiteboardColor.cgColor)
            context.fill(bounds)
        }

        for item in items {
            let fadeAlpha = autoEraseAlpha(for: item, now: now)
            guard fadeAlpha > 0.01 else { continue }
            drawItem(item, extraAlpha: fadeAlpha, in: context)

            if showSelectionChrome && selectedIDs.contains(item.id) {
                drawSelectionBox(for: item.boundingBox, in: context)
            }
        }

        if let preview = inProgressItem {
            drawItem(preview, extraAlpha: 1.0, in: context)
        }

        if showSelectionChrome, let marquee = marqueeRect {
            let standardized = marquee.standardized
            context.saveGState()
            context.setFillColor(NSColor.controlAccentColor.withAlphaComponent(0.12).cgColor)
            context.setStrokeColor(NSColor.controlAccentColor.withAlphaComponent(0.85).cgColor)
            context.setLineWidth(1.5)
            context.setLineDash(phase: 0, lengths: [5, 4])
            context.fill(standardized)
            context.stroke(standardized)
            context.restoreGState()
        }
    }

    private static func autoEraseAlpha(for item: AnnotationItem, now: TimeInterval) -> Double {
        guard let expiresAt = item.expiresAt else { return 1.0 }
        let remaining = expiresAt - now
        if remaining <= 0 { return 0.0 }
        if remaining < 0.55 {
            return max(0.0, remaining / 0.55)
        }
        return 1.0
    }

    private static func drawItem(_ item: AnnotationItem, extraAlpha: Double, in context: CGContext) {
        context.saveGState()
        defer { context.restoreGState() }

        let alpha = item.opacity * extraAlpha
        let strokeColor = item.color.withAlpha(alpha).cgColor
        context.setLineCap(.round)
        context.setLineJoin(.round)

        switch item.geometry {
        case .freehand(let points):
            guard !points.isEmpty else { return }
            let path = smoothedPath(from: points)
            strokePath(path, item: item, alpha: alpha, lineWidth: item.lineWidth, in: context)

        case .highlighter(let points):
            guard !points.isEmpty else { return }
            let path = smoothedPath(from: points)
            context.setBlendMode(.normal)
            strokePath(path, item: item, alpha: alpha, lineWidth: item.lineWidth * 3.0, in: context)

        case .arrow(let start, let end):
            let shaftPath = CGMutablePath()
            shaftPath.move(to: start)
            shaftPath.addLine(to: end)
            strokePath(shaftPath, item: item, alpha: alpha, lineWidth: item.lineWidth, in: context)

            // Crisp arrowhead proportional to line width
            let angle = atan2(end.y - start.y, end.x - start.x)
            let headLength = max(item.lineWidth * 3.2, 16)
            let headSpread: CGFloat = .pi / 6.5
            let p1 = CGPoint(
                x: end.x - headLength * cos(angle - headSpread),
                y: end.y - headLength * sin(angle - headSpread)
            )
            let p2 = CGPoint(
                x: end.x - headLength * cos(angle + headSpread),
                y: end.y - headLength * sin(angle + headSpread)
            )
            let headPath = CGMutablePath()
            headPath.move(to: p1)
            headPath.addLine(to: end)
            headPath.addLine(to: p2)
            strokePath(headPath, item: item, alpha: alpha, lineWidth: item.lineWidth, in: context)

        case .rectangle(let rect, let filled):
            let s = rect.standardized
            let path = CGPath(roundedRect: s, cornerWidth: 4, cornerHeight: 4, transform: nil)
            if filled {
                context.setFillColor(item.color.withAlpha(alpha * 0.28).cgColor)
                context.addPath(path)
                context.fillPath()
            }
            strokePath(path, item: item, alpha: alpha, lineWidth: item.lineWidth, in: context)

        case .ellipse(let rect, let filled):
            let s = rect.standardized
            let path = CGPath(ellipseIn: s, transform: nil)
            if filled {
                context.setFillColor(item.color.withAlpha(alpha * 0.28).cgColor)
                context.addPath(path)
                context.fillPath()
            }
            strokePath(path, item: item, alpha: alpha, lineWidth: item.lineWidth, in: context)

        case .text(let origin, let content, let fontName, let fontSize):
            guard !content.isEmpty else { return }
            let font = NSFont(name: fontName, size: fontSize) ?? NSFont.systemFont(ofSize: fontSize, weight: .semibold)
            let nsColor = NSColor(cgColor: strokeColor) ?? .labelColor
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: nsColor
            ]
            let attrString = NSAttributedString(string: content, attributes: attributes)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            attrString.draw(at: origin)
            NSGraphicsContext.restoreGraphicsState()
        }
    }

    private static func strokePath(
        _ path: CGPath,
        item: AnnotationItem,
        alpha: Double,
        lineWidth: CGFloat,
        in context: CGContext
    ) {
        context.saveGState()
        defer { context.restoreGState() }

        context.setLineWidth(lineWidth)
        context.setLineCap(.round)
        context.setLineJoin(.round)

        if let secondColor = item.secondaryGradientColor {
            let box = path.boundingBoxOfPath
            context.addPath(path)
            context.replacePathWithStrokedPath()
            context.clip()

            let colors = [
                item.color.withAlpha(alpha).cgColor,
                secondColor.withAlpha(alpha).cgColor
            ] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                context.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: box.minX, y: box.minY),
                    end: CGPoint(x: box.maxX, y: box.maxY),
                    options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
                )
            }
        } else {
            context.setStrokeColor(item.color.withAlpha(alpha).cgColor)
            context.addPath(path)
            context.strokePath()
        }
    }

    private static func smoothedPath(from points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        guard let first = points.first else { return path }
        if points.count == 1 {
            path.addEllipse(in: CGRect(x: first.x - 1, y: first.y - 1, width: 2, height: 2))
            return path
        }
        path.move(to: first)
        if points.count == 2 {
            path.addLine(to: points[1])
            return path
        }
        for i in 1..<(points.count - 1) {
            let mid = CGPoint(
                x: (points[i].x + points[i + 1].x) / 2.0,
                y: (points[i].y + points[i + 1].y) / 2.0
            )
            path.addQuadCurve(to: mid, control: points[i])
        }
        if let last = points.last {
            path.addLine(to: last)
        }
        return path
    }

    private static func drawSelectionBox(for rect: CGRect, in context: CGContext) {
        context.saveGState()
        context.setStrokeColor(NSColor.controlAccentColor.cgColor)
        context.setLineWidth(1.5)
        context.setLineDash(phase: 0, lengths: [4, 3])
        context.stroke(rect)
        context.restoreGState()
    }
}
