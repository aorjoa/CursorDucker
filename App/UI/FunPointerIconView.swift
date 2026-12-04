import CursorDuckerCore
import SwiftUI

/// Renders crisp, uniform-stroke monochrome outline icons for every `FunPointerStyle`,
/// ensuring every picker icon accurately matches its rendered cursor pointer (including
/// custom vector outlines for Rubber Duck, Laser Stick, Rocket, and Smiley Emoji).
public struct FunPointerIconView: View {
    public let style: FunPointerStyle
    public var size: CGFloat = 15
    public var lineWidth: CGFloat = 1.35

    public init(style: FunPointerStyle, size: CGFloat = 15, lineWidth: CGFloat = 1.35) {
        self.style = style
        self.size = size
        self.lineWidth = lineWidth
    }

    public var body: some View {
        switch style {
        case .none:
            Image(systemName: "circle.dashed")
                .font(.system(size: size * 0.88, weight: .regular))
        case .handStick:
            Image(systemName: "hand.point.up")
                .font(.system(size: size * 0.88, weight: .regular))
        case .rubberDuck:
            RubberDuckOutlineIcon(lineWidth: lineWidth)
                .frame(width: size, height: size)
        case .magicWand:
            Image(systemName: "wand.and.stars")
                .font(.system(size: size * 0.88, weight: .regular))
        case .catPaw:
            Image(systemName: "pawprint")
                .font(.system(size: size * 0.88, weight: .regular))
        case .laserWand:
            LaserStickOutlineIcon(lineWidth: lineWidth)
                .frame(width: size, height: size)
        case .rocket:
            RocketOutlineIcon(lineWidth: lineWidth)
                .frame(width: size, height: size)
        case .customEmoji:
            Image(systemName: "bird")
                .font(.system(size: size * 0.88, weight: .regular))
        }
    }
}

// MARK: - Custom Outline Vector Icons (16×16 normalized coordinate space)

private struct RubberDuckOutlineIcon: View {
    let lineWidth: CGFloat

    var body: some View {
        Canvas { ctx, size in
            let sx = size.width / 16.0
            let sy = size.height / 16.0
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: x * sx, y: y * sy)
            }

            let strokeStyle = StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)

            // Classic rubber duck silhouette facing left (bill -> head -> back -> upturned tail -> belly -> chest)
            var body = Path()
            // Start under the bill / throat
            body.move(to: pt(4.1, 6.9))
            // Lower bill to bill tip
            body.addQuadCurve(to: pt(1.2, 6.2), control: pt(2.2, 7.2))
            // Upper bill to forehead
            body.addQuadCurve(to: pt(4.0, 4.7), control: pt(1.5, 4.7))
            // Round crown & back of head
            body.addCurve(
                to: pt(9.0, 5.2),
                control1: pt(4.6, 1.8),
                control2: pt(8.8, 2.0)
            )
            // Back of neck dipping smoothly onto back
            body.addQuadCurve(to: pt(8.9, 8.2), control: pt(9.2, 6.9))
            // Back across to upturned duck tail tip
            body.addQuadCurve(to: pt(14.5, 7.2), control: pt(12.2, 8.4))
            // Curved tail underside & buoyant belly
            body.addCurve(
                to: pt(8.4, 13.8),
                control1: pt(14.7, 11.4),
                control2: pt(12.2, 13.8)
            )
            // Front chest curving up to throat
            body.addCurve(
                to: pt(4.1, 6.9),
                control1: pt(4.2, 13.8),
                control2: pt(2.7, 10.1)
            )
            body.closeSubpath()
            ctx.stroke(body, with: .foreground, style: strokeStyle)

            // Little curved wing stroke on body
            var wing = Path()
            wing.move(to: pt(7.2, 9.6))
            wing.addQuadCurve(to: pt(11.4, 9.8), control: pt(9.4, 11.7))
            ctx.stroke(wing, with: .foreground, style: StrokeStyle(lineWidth: max(lineWidth * 0.88, 1.0), lineCap: .round))

            // Eye dot
            let eyeR = max(0.85 * min(sx, sy), 0.75)
            let eyeRect = CGRect(x: 5.8 * sx - eyeR, y: 4.9 * sy - eyeR, width: eyeR * 2, height: eyeR * 2)
            ctx.fill(Path(ellipseIn: eyeRect), with: .foreground)
        }
    }
}

private struct LaserStickOutlineIcon: View {
    let lineWidth: CGFloat

    var body: some View {
        Canvas { ctx, size in
            let sx = size.width / 16.0
            let sy = size.height / 16.0
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: x * sx, y: y * sy)
            }

            let strokeStyle = StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)

            // Diagonal stick handle from bottom-right to near top-left tip
            var stick = Path()
            stick.move(to: pt(14.0, 14.0))
            stick.addLine(to: pt(6.5, 6.5))
            ctx.stroke(stick, with: .foreground, style: strokeStyle)

            // Glowing emitter ring at tip
            let dotR: CGFloat = 2.0
            let dotRect = CGRect(
                x: (4.9 - dotR) * sx,
                y: (4.9 - dotR) * sy,
                width: dotR * 2 * sx,
                height: dotR * 2 * sy
            )
            ctx.stroke(Path(ellipseIn: dotRect), with: .foreground, style: strokeStyle)

            // Crisp radiant laser beams around tip
            var rays = Path()
            rays.move(to: pt(4.9, 1.1))
            rays.addLine(to: pt(4.9, 2.0))
            rays.move(to: pt(1.1, 4.9))
            rays.addLine(to: pt(2.0, 4.9))
            rays.move(to: pt(2.1, 2.1))
            rays.addLine(to: pt(2.8, 2.8))
            rays.move(to: pt(8.1, 2.1))
            rays.addLine(to: pt(7.4, 2.8))
            rays.move(to: pt(2.1, 8.1))
            rays.addLine(to: pt(2.8, 7.4))
            ctx.stroke(rays, with: .foreground, style: StrokeStyle(lineWidth: max(lineWidth * 0.88, 1.0), lineCap: .round))
        }
    }
}

private struct RocketOutlineIcon: View {
    let lineWidth: CGFloat

    var body: some View {
        Canvas { ctx, size in
            let sx = size.width / 16.0
            let sy = size.height / 16.0
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: x * sx, y: y * sy)
            }

            let strokeStyle = StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)

            // Angled rocket fuselage pointing top-left (matches the Rocket pointer orientation!)
            var hull = Path()
            hull.move(to: pt(2.0, 2.0))
            hull.addQuadCurve(to: pt(11.6, 8.4), control: pt(8.4, 2.2))
            hull.addLine(to: pt(8.4, 11.6))
            hull.addQuadCurve(to: pt(2.0, 2.0), control: pt(2.2, 8.4))
            hull.closeSubpath()
            ctx.stroke(hull, with: .foreground, style: strokeStyle)

            // Upper-right & lower-left fins
            var fins = Path()
            fins.move(to: pt(9.8, 6.2))
            fins.addLine(to: pt(13.2, 6.6))
            fins.addLine(to: pt(11.6, 8.4))

            fins.move(to: pt(6.2, 9.8))
            fins.addLine(to: pt(6.6, 13.2))
            fins.addLine(to: pt(8.4, 11.6))
            ctx.stroke(fins, with: .foreground, style: strokeStyle)

            // Porthole window
            let winR: CGFloat = 1.45
            let winRect = CGRect(
                x: (6.3 - winR) * sx,
                y: (6.3 - winR) * sy,
                width: winR * 2 * sx,
                height: winR * 2 * sy
            )
            ctx.stroke(Path(ellipseIn: winRect), with: .foreground, style: StrokeStyle(lineWidth: max(lineWidth * 0.85, 1.0)))

            // Little exhaust flame chevron at tail
            var flame = Path()
            flame.move(to: pt(10.8, 12.2))
            flame.addLine(to: pt(13.8, 13.8))
            flame.addLine(to: pt(12.2, 10.8))
            ctx.stroke(flame, with: .foreground, style: StrokeStyle(lineWidth: max(lineWidth * 0.88, 1.0), lineCap: .round, lineJoin: .round))
        }
    }
}
