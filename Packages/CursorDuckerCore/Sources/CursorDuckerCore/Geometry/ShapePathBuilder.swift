import CoreGraphics
import Foundation

public enum ClickKind: String, Codable, Equatable, Sendable {
    case primary
    case secondary
}

public struct ClickRingSpec: Equatable, Sendable {
    public let diameter: CGFloat
    public let lineWidth: CGFloat
    public let opacity: Double
    public let dashPattern: [CGFloat]

    public init(diameter: CGFloat, lineWidth: CGFloat, opacity: Double, dashPattern: [CGFloat] = []) {
        self.diameter = diameter
        self.lineWidth = lineWidth
        self.opacity = opacity
        self.dashPattern = dashPattern
    }
}

public enum ShapePathBuilder {
    /// Builds a closed CGPath centered strictly on `center` for the given halo/spotlight shape.
    public static func path(
        for shape: HaloShape,
        center: CGPoint,
        diameter: CGFloat
    ) -> CGPath {
        let radius = max(diameter, 1.0) / 2.0
        let rect = CGRect(
            x: center.x - radius,
            y: center.y - radius,
            width: radius * 2.0,
            height: radius * 2.0
        )
        return path(for: shape, in: rect)
    }

    /// Builds a closed CGPath fitting an arbitrary (non-square) bounding rectangle `rect`
    /// so width and height can expand independently (ellipse, rounded rectangle, or diamond).
    public static func path(
        for shape: HaloShape,
        in rect: CGRect
    ) -> CGPath {
        let s = rect.standardized
        let safeRect = CGRect(
            x: s.origin.x,
            y: s.origin.y,
            width: max(s.width, 1.0),
            height: max(s.height, 1.0)
        )

        switch shape {
        case .circle:
            return CGPath(ellipseIn: safeRect, transform: nil)

        case .roundedSquare:
            let minSide = min(safeRect.width, safeRect.height)
            let cornerRadius = min(minSide * 0.26, 22.0)
            return CGPath(
                roundedRect: safeRect,
                cornerWidth: cornerRadius,
                cornerHeight: cornerRadius,
                transform: nil
            )

        case .diamond:
            let path = CGMutablePath()
            path.move(to: CGPoint(x: safeRect.midX, y: safeRect.maxY))
            path.addLine(to: CGPoint(x: safeRect.maxX, y: safeRect.midY))
            path.addLine(to: CGPoint(x: safeRect.midX, y: safeRect.minY))
            path.addLine(to: CGPoint(x: safeRect.minX, y: safeRect.midY))
            path.closeSubpath()
            return path
        }
    }

    /// Builds an even-odd path covering `bounds` with a clear cutout centered on `center`.
    public static func spotlightMaskPath(
        bounds: CGRect,
        cutoutShape: HaloShape,
        center: CGPoint,
        diameter: CGFloat
    ) -> CGPath {
        let composite = CGMutablePath()
        composite.addRect(bounds)
        composite.addPath(path(for: cutoutShape, center: center, diameter: diameter))
        return composite
    }

    /// Computes a brief, tactile scale multiplier for the main halo right after a click
    /// (quick dip to 0.87x followed by a subtle spring rebound to 1.0x). Returns 1.0 in Reduced Motion.
    public static func clickSqueezeScale(
        sinceClickElapsed elapsed: TimeInterval,
        reducedMotion: Bool
    ) -> CGFloat {
        guard !reducedMotion, elapsed >= 0, elapsed < 0.22 else { return 1.0 }
        let t = elapsed / 0.22
        if t < 0.35 {
            // Quick tactile dip
            let u = t / 0.35
            return CGFloat(1.0 - 0.13 * sin(u * .pi / 2.0))
        } else {
            // Smooth spring rebound with slight overshoot
            let u = (t - 0.35) / 0.65
            let damp = exp(-4.0 * u) * cos(u * .pi * 1.4)
            return CGFloat(1.0 - 0.13 * damp)
        }
    }

    /// Computes a playful click-nod angle (in radians) for fun pointer sticks right after a click,
    /// like tapping a teacher's pointer stick or bobbing the rubber duck. Returns 0 in Reduced Motion.
    public static func clickNodAngleRadians(
        sinceClickElapsed elapsed: TimeInterval,
        reducedMotion: Bool
    ) -> CGFloat {
        guard !reducedMotion, elapsed >= 0, elapsed < 0.26 else { return 0 }
        let t = elapsed / 0.26
        let maxAngle: CGFloat = 0.24 // ~13.7 degrees
        if t < 0.30 {
            let u = t / 0.30
            return maxAngle * CGFloat(sin(u * .pi / 2.0))
        } else {
            let u = (t - 0.30) / 0.70
            let damped = exp(-4.2 * u) * cos(u * .pi * 1.6)
            return maxAngle * CGFloat(damped)
        }
    }

    /// Returns ring specifications for click feedback at normalized animation progress `t` in `[0, 1]`.
    /// Primary clicks render 1 ring; secondary clicks render 2 concentric rings so they remain
    /// distinguishable even without color (grayscale / color-vision deficiency).
    /// When `reducedMotion` is true, rings stay stationary and fade gently without expanding.
    public static func clickRings(
        kind: ClickKind,
        baseDiameter: CGFloat,
        outlineThickness: CGFloat,
        progress t: Double,
        reducedMotion: Bool
    ) -> [ClickRingSpec] {
        let clampedT = min(max(t, 0.0), 1.0)
        let eased = 1.0 - pow(1.0 - clampedT, 3.0)
        let fade = max(0.0, 1.0 - clampedT)
        let ringWidth = max(outlineThickness, 2.5)

        if reducedMotion {
            let stationaryFade = clampedT < 0.65 ? 1.0 : max(0.0, (1.0 - clampedT) / 0.35)
            switch kind {
            case .primary:
                return [
                    ClickRingSpec(
                        diameter: baseDiameter * 0.92,
                        lineWidth: ringWidth,
                        opacity: stationaryFade
                    )
                ]
            case .secondary:
                return [
                    ClickRingSpec(
                        diameter: baseDiameter * 0.72,
                        lineWidth: ringWidth,
                        opacity: stationaryFade
                    ),
                    ClickRingSpec(
                        diameter: baseDiameter * 1.16,
                        lineWidth: max(2.0, ringWidth * 0.85),
                        opacity: stationaryFade * 0.9,
                        dashPattern: [6, 4]
                    )
                ]
            }
        } else {
            switch kind {
            case .primary:
                let diameter = baseDiameter * (0.55 + 0.95 * eased)
                return [
                    ClickRingSpec(
                        diameter: diameter,
                        lineWidth: ringWidth,
                        opacity: fade
                    )
                ]
            case .secondary:
                let innerDiameter = baseDiameter * (0.45 + 0.70 * eased)
                let outerDiameter = baseDiameter * (0.78 + 1.05 * eased)
                return [
                    ClickRingSpec(
                        diameter: innerDiameter,
                        lineWidth: ringWidth,
                        opacity: fade
                    ),
                    ClickRingSpec(
                        diameter: outerDiameter,
                        lineWidth: max(2.0, ringWidth * 0.85),
                        opacity: fade * 0.92,
                        dashPattern: [6, 4]
                    )
                ]
            }
        }
    }
}
