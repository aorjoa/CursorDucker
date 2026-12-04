import AppKit
import CoreGraphics
import CursorDuckerCore

public struct FunPointerSprite {
    public let image: CGImage
    public let logicalSize: CGSize
    /// Normalized CoreAnimation anchorPoint `(0...1, 0...1)` in bottom-left origin matching the exact pointing tip.
    public let hotspotAnchorPoint: CGPoint
}

/// Renders handcrafted Retina vector illustrations for Fun Pointer Mode
/// (Pointer Hand Stick, CursorDucker Rubber Duck, Magic Wand, Cat Paw, Laser Stick, Rocket, and Custom Emoji).
/// Every sprite bakes clean dark outlines and subtle shadows so it reads sharply on both light slides and dark IDEs.
public enum FunPointerRenderer {
    private static let baseWidth: CGFloat = 156
    private static let baseHeight: CGFloat = 180
    /// Exact pointing tip in logical base coordinates (bottom-left origin).
    private static let baseTip = CGPoint(x: 38, y: 150)

    public static func makeSprite(
        style: FunPointerStyle,
        scaleFactor: CGFloat,
        showStick: Bool,
        accentColor: RGBAColor,
        customEmoji: String,
        backingScale: CGFloat
    ) -> FunPointerSprite? {
        guard style != .none else { return nil }

        let userScale = HaloSettings.clampFunPointerScale(scaleFactor)
        let logicalSize = CGSize(
            width: ceil(baseWidth * userScale),
            height: ceil(baseHeight * userScale)
        )
        let pixelW = max(Int((logicalSize.width * backingScale).rounded()), 4)
        let pixelH = max(Int((logicalSize.height * backingScale).rounded()), 4)

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: pixelW,
            height: pixelH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.scaleBy(x: backingScale * userScale, y: backingScale * userScale)
        ctx.setShouldAntialias(true)
        ctx.setAllowsAntialiasing(true)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // Subtle drop shadow so light illustrations pop on white Keynote slides too
        ctx.saveGState()
        ctx.setShadow(
            offset: CGSize(width: 2, height: -3),
            blur: 5.5,
            color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.34)
        )

        switch style {
        case .none:
            break
        case .handStick:
            drawPointingHand(in: ctx, tip: baseTip, cuffColor: accentColor, showStick: showStick)

        case .rubberDuck:
            if showStick {
                drawPresenterStick(in: ctx, start: CGPoint(x: 78, y: 122), end: CGPoint(x: 128, y: 18), cuffColor: .amber)
            }
            drawRubberDuck(in: ctx, beakTip: baseTip)

        case .magicWand:
            drawMagicWand(in: ctx, starCenter: baseTip, accentColor: accentColor)

        case .catPaw:
            drawCatPaw(in: ctx, tip: baseTip, showStick: showStick)

        case .laserWand:
            drawLaserStick(in: ctx, tip: baseTip, laserColor: accentColor)

        case .rocket:
            drawRocketPointer(in: ctx, noseTip: baseTip, accentColor: accentColor)

        case .customEmoji:
            if showStick {
                drawPresenterStick(in: ctx, start: CGPoint(x: 62, y: 122), end: CGPoint(x: 122, y: 18), cuffColor: accentColor)
            }
            drawEmojiTopper(in: ctx, emoji: customEmoji, tip: baseTip)
        }

        ctx.restoreGState()

        guard let image = ctx.makeImage() else { return nil }
        let anchor = CGPoint(
            x: baseTip.x / baseWidth,
            y: baseTip.y / baseHeight
        )
        return FunPointerSprite(
            image: image,
            logicalSize: logicalSize,
            hotspotAnchorPoint: anchor
        )
    }

    // MARK: - Shared Tapered Teacher's Pointer Stick

    private static func drawPresenterStick(
        in ctx: CGContext,
        start: CGPoint,
        end: CGPoint,
        cuffColor: RGBAColor
    ) {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let length = max(hypot(dx, dy), 1)
        let nx = -dy / length
        let ny = dx / length

        let topHalfW: CGFloat = 3.2
        let botHalfW: CGFloat = 6.2

        let stickPath = CGMutablePath()
        stickPath.move(to: CGPoint(x: start.x + nx * topHalfW, y: start.y + ny * topHalfW))
        stickPath.addLine(to: CGPoint(x: end.x + nx * botHalfW, y: end.y + ny * botHalfW))
        stickPath.addQuadCurve(
            to: CGPoint(x: end.x - nx * botHalfW, y: end.y - ny * botHalfW),
            control: CGPoint(x: end.x + dx / length * 6, y: end.y + dy / length * 6)
        )
        stickPath.addLine(to: CGPoint(x: start.x - nx * topHalfW, y: start.y - ny * topHalfW))
        stickPath.closeSubpath()

        // Warm sleek birch/ivory wand fill
        ctx.saveGState()
        ctx.addPath(stickPath)
        ctx.setFillColor(CGColor(red: 0.96, green: 0.93, blue: 0.87, alpha: 1.0))
        ctx.fillPath()

        // Accent grip band near the bottom handle
        let gripStart = CGPoint(x: start.x + dx * 0.72, y: start.y + dy * 0.72)
        ctx.addPath(stickPath)
        ctx.clip()
        let gripPath = CGMutablePath()
        gripPath.move(to: CGPoint(x: gripStart.x + nx * 10, y: gripStart.y + ny * 10))
        gripPath.addLine(to: CGPoint(x: end.x + nx * 10 + dx * 0.1, y: end.y + ny * 10 + dy * 0.1))
        gripPath.addLine(to: CGPoint(x: end.x - nx * 10 + dx * 0.1, y: end.y - ny * 10 + dy * 0.1))
        gripPath.addLine(to: CGPoint(x: gripStart.x - nx * 10, y: gripStart.y - ny * 10))
        gripPath.closeSubpath()
        ctx.addPath(gripPath)
        ctx.setFillColor(cuffColor.cgColor)
        ctx.fillPath()
        ctx.restoreGState()

        // Crisp dark outline
        ctx.saveGState()
        ctx.addPath(stickPath)
        ctx.setStrokeColor(CGColor(red: 0.12, green: 0.13, blue: 0.16, alpha: 0.95))
        ctx.setLineWidth(2.4)
        ctx.strokePath()
        ctx.restoreGState()
    }

    // MARK: - 1. Pointing Hand (Inspired by User's Sketch)

    private static func drawPointingHand(in ctx: CGContext, tip: CGPoint, cuffColor: RGBAColor, showStick: Bool) {
        ctx.saveGState()
        defer { ctx.restoreGState() }

        // Tilt ~18 degrees counterclockwise so finger, cuff, and stick share one exact collinear axis
        ctx.translateBy(x: tip.x, y: tip.y)
        ctx.rotate(by: 0.30)

        if showStick {
            // Centered dead-middle on the cuff (`x = 0.5`, `y = -50.5`) extending straight down the hand axis
            drawPresenterStick(
                in: ctx,
                start: CGPoint(x: 0.5, y: -50.5),
                end: CGPoint(x: 0.5, y: -138),
                cuffColor: cuffColor
            )
        }

        let ink = CGColor(red: 0.11, green: 0.12, blue: 0.15, alpha: 1.0)
        let gloveWhite = CGColor(red: 0.99, green: 0.99, blue: 1.0, alpha: 1.0)

        // Pointing index finger + curled fingers + palm silhouette
        let handPath = CGMutablePath()
        handPath.move(to: CGPoint(x: 0, y: 0))
        handPath.addCurve(
            to: CGPoint(x: 7.5, y: -22),
            control1: CGPoint(x: 6.5, y: -1),
            control2: CGPoint(x: 7.5, y: -12)
        )
        handPath.addCurve(
            to: CGPoint(x: 15.5, y: -26),
            control1: CGPoint(x: 12.5, y: -19),
            control2: CGPoint(x: 16.5, y: -21)
        )
        handPath.addCurve(
            to: CGPoint(x: 17.5, y: -38),
            control1: CGPoint(x: 20, y: -28),
            control2: CGPoint(x: 21, y: -35)
        )
        handPath.addCurve(
            to: CGPoint(x: 9, y: -48),
            control1: CGPoint(x: 16, y: -45),
            control2: CGPoint(x: 12, y: -48)
        )
        handPath.addLine(to: CGPoint(x: -7, y: -48))
        handPath.addCurve(
            to: CGPoint(x: -17, y: -34),
            control1: CGPoint(x: -14, y: -46),
            control2: CGPoint(x: -19, y: -40)
        )
        handPath.addCurve(
            to: CGPoint(x: -7, y: -24),
            control1: CGPoint(x: -16, y: -27),
            control2: CGPoint(x: -11, y: -25)
        )
        handPath.addCurve(
            to: CGPoint(x: 0, y: 0),
            control1: CGPoint(x: -7, y: -12),
            control2: CGPoint(x: -5.5, y: -1)
        )
        handPath.closeSubpath()

        ctx.addPath(handPath)
        ctx.setFillColor(gloveWhite)
        ctx.fillPath()

        ctx.addPath(handPath)
        ctx.setStrokeColor(ink)
        ctx.setLineWidth(2.6)
        ctx.strokePath()

        // Cartoon glove knuckle lines
        ctx.setStrokeColor(ink)
        ctx.setLineWidth(1.8)
        ctx.move(to: CGPoint(x: 5, y: -25))
        ctx.addLine(to: CGPoint(x: 5, y: -33))
        ctx.move(to: CGPoint(x: 11, y: -28))
        ctx.addLine(to: CGPoint(x: 11, y: -35))
        ctx.strokePath()

        // Cuff band right under the hand
        let cuffRect = CGRect(x: -9.5, y: -55, width: 20, height: 9)
        let cuffPath = CGPath(roundedRect: cuffRect, cornerWidth: 3, cornerHeight: 3, transform: nil)
        ctx.addPath(cuffPath)
        ctx.setFillColor(cuffColor.cgColor)
        ctx.fillPath()
        ctx.addPath(cuffPath)
        ctx.setStrokeColor(ink)
        ctx.setLineWidth(2.4)
        ctx.strokePath()
    }

    // MARK: - 2. Signature CursorDucker Rubber Duck

    private static func drawRubberDuck(in ctx: CGContext, beakTip: CGPoint) {
        ctx.saveGState()
        defer { ctx.restoreGState() }

        let ink = CGColor(red: 0.14, green: 0.12, blue: 0.10, alpha: 1.0)
        let duckYellow = CGColor(red: 1.0, green: 0.83, blue: 0.16, alpha: 1.0)
        let duckHighlight = CGColor(red: 1.0, green: 0.94, blue: 0.56, alpha: 0.85)
        let beakOrange = CGColor(red: 0.99, green: 0.48, blue: 0.14, alpha: 1.0)

        ctx.translateBy(x: beakTip.x, y: beakTip.y)

        let beak = CGMutablePath()
        beak.move(to: CGPoint(x: 0, y: 0))
        beak.addCurve(to: CGPoint(x: 17, y: 3), control1: CGPoint(x: 4, y: 5), control2: CGPoint(x: 12, y: 5))
        beak.addLine(to: CGPoint(x: 16, y: -9))
        beak.addCurve(to: CGPoint(x: 0, y: 0), control1: CGPoint(x: 10, y: -9), control2: CGPoint(x: 3, y: -5))
        beak.closeSubpath()

        let body = CGMutablePath()
        body.move(to: CGPoint(x: 20, y: -18))
        body.addCurve(to: CGPoint(x: 68, y: -20), control1: CGPoint(x: 20, y: -46), control2: CGPoint(x: 66, y: -46))
        body.addCurve(to: CGPoint(x: 75, y: -6), control1: CGPoint(x: 74, y: -16), control2: CGPoint(x: 77, y: -10))
        body.addCurve(to: CGPoint(x: 56, y: -12), control1: CGPoint(x: 68, y: -6), control2: CGPoint(x: 62, y: -10))
        body.addCurve(to: CGPoint(x: 44, y: -10), control1: CGPoint(x: 50, y: -14), control2: CGPoint(x: 46, y: -12))
        body.closeSubpath()

        ctx.addPath(body)
        ctx.setFillColor(duckYellow)
        ctx.fillPath()
        ctx.addPath(body)
        ctx.setStrokeColor(ink)
        ctx.setLineWidth(2.6)
        ctx.strokePath()

        let headRect = CGRect(x: 12, y: -16, width: 34, height: 32)
        let head = CGPath(ellipseIn: headRect, transform: nil)
        ctx.addPath(head)
        ctx.setFillColor(duckYellow)
        ctx.fillPath()
        ctx.addPath(head)
        ctx.setStrokeColor(ink)
        ctx.setLineWidth(2.6)
        ctx.strokePath()

        ctx.addPath(beak)
        ctx.setFillColor(beakOrange)
        ctx.fillPath()
        ctx.addPath(beak)
        ctx.setStrokeColor(ink)
        ctx.setLineWidth(2.3)
        ctx.strokePath()

        let wing = CGMutablePath()
        wing.move(to: CGPoint(x: 34, y: -23))
        wing.addCurve(to: CGPoint(x: 58, y: -24), control1: CGPoint(x: 40, y: -34), control2: CGPoint(x: 56, y: -33))
        ctx.addPath(wing)
        ctx.setStrokeColor(CGColor(red: 0.84, green: 0.60, blue: 0.06, alpha: 0.9))
        ctx.setLineWidth(2.2)
        ctx.strokePath()

        ctx.addEllipse(in: CGRect(x: 24, y: 7, width: 10, height: 5))
        ctx.setFillColor(duckHighlight)
        ctx.fillPath()

        ctx.addEllipse(in: CGRect(x: 19, y: -1, width: 6.5, height: 6.5))
        ctx.setFillColor(ink)
        ctx.fillPath()
        ctx.addEllipse(in: CGRect(x: 20.4, y: 3.1, width: 2.2, height: 2.2))
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fillPath()

        ctx.addEllipse(in: CGRect(x: 25, y: -8, width: 6, height: 4))
        ctx.setFillColor(CGColor(red: 1.0, green: 0.45, blue: 0.42, alpha: 0.45))
        ctx.fillPath()
    }

    // MARK: - 3. Magic Wand

    private static func drawMagicWand(in ctx: CGContext, starCenter: CGPoint, accentColor: RGBAColor) {
        let ink = CGColor(red: 0.10, green: 0.10, blue: 0.14, alpha: 1.0)
        let start = CGPoint(x: starCenter.x + 10, y: starCenter.y - 12)
        let end = CGPoint(x: 120, y: 18)

        ctx.saveGState()
        ctx.move(to: start)
        ctx.addLine(to: end)
        ctx.setStrokeColor(ink)
        ctx.setLineWidth(10)
        ctx.strokePath()

        ctx.move(to: start)
        ctx.addLine(to: end)
        ctx.setStrokeColor(CGColor(red: 0.22, green: 0.20, blue: 0.30, alpha: 1.0))
        ctx.setLineWidth(6.5)
        ctx.strokePath()

        let bandEnd = CGPoint(x: start.x + (end.x - start.x) * 0.20, y: start.y + (end.y - start.y) * 0.20)
        ctx.move(to: start)
        ctx.addLine(to: bandEnd)
        ctx.setStrokeColor(CGColor(red: 1.0, green: 0.82, blue: 0.24, alpha: 1.0))
        ctx.setLineWidth(7.2)
        ctx.strokePath()
        ctx.restoreGState()

        let star = starPath(center: starCenter, outerRadius: 20, innerRadius: 9, points: 5)
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: 10, color: accentColor.withAlpha(0.85).cgColor)
        ctx.addPath(star)
        ctx.setFillColor(CGColor(red: 1.0, green: 0.86, blue: 0.24, alpha: 1.0))
        ctx.fillPath()
        ctx.restoreGState()

        ctx.addPath(star)
        ctx.setStrokeColor(ink)
        ctx.setLineWidth(2.2)
        ctx.strokePath()

        for (offset, radius) in [(CGPoint(x: -18, y: -14), CGFloat(4.5)), (CGPoint(x: 24, y: 12), CGFloat(4.0))] {
            let mini = starPath(
                center: CGPoint(x: starCenter.x + offset.x, y: starCenter.y + offset.y),
                outerRadius: radius,
                innerRadius: radius * 0.4,
                points: 4
            )
            ctx.addPath(mini)
            ctx.setFillColor(CGColor(red: 1.0, green: 0.96, blue: 0.68, alpha: 1.0))
            ctx.fillPath()
        }
    }

    // MARK: - 4. Cute Cat Paw

    private static func drawCatPaw(in ctx: CGContext, tip: CGPoint, showStick: Bool) {
        ctx.saveGState()
        defer { ctx.restoreGState() }

        ctx.translateBy(x: tip.x + 12, y: tip.y - 22)
        ctx.rotate(by: 0.34)

        if showStick {
            drawPresenterStick(
                in: ctx,
                start: CGPoint(x: 0, y: -18),
                end: CGPoint(x: 0, y: -115),
                cuffColor: RGBAColor(red: 0.98, green: 0.62, blue: 0.72)
            )
        }

        let ink = CGColor(red: 0.16, green: 0.14, blue: 0.16, alpha: 1.0)
        let fur = CGColor(red: 0.99, green: 0.97, blue: 0.95, alpha: 1.0)
        let pink = CGColor(red: 0.99, green: 0.56, blue: 0.68, alpha: 1.0)

        let pawRect = CGRect(x: -22, y: -24, width: 44, height: 46)
        let paw = CGPath(roundedRect: pawRect, cornerWidth: 20, cornerHeight: 20, transform: nil)
        ctx.addPath(paw)
        ctx.setFillColor(fur)
        ctx.fillPath()
        ctx.addPath(paw)
        ctx.setStrokeColor(ink)
        ctx.setLineWidth(2.6)
        ctx.strokePath()

        ctx.addEllipse(in: CGRect(x: -11, y: -14, width: 22, height: 16))
        ctx.setFillColor(pink)
        ctx.fillPath()

        let toes: [CGRect] = [
            CGRect(x: -16, y: 3, width: 8, height: 10),
            CGRect(x: -7, y: 9, width: 8, height: 11),
            CGRect(x: 3, y: 8, width: 8, height: 11),
            CGRect(x: 11, y: 1, width: 8, height: 10)
        ]
        for toe in toes {
            ctx.addEllipse(in: toe)
            ctx.setFillColor(pink)
            ctx.fillPath()
        }
    }

    // MARK: - 5. Laser Presenter Stick

    private static func drawLaserStick(in ctx: CGContext, tip: CGPoint, laserColor: RGBAColor) {
        let start = CGPoint(x: tip.x + 4, y: tip.y - 5)
        let end = CGPoint(x: 122, y: 18)

        ctx.saveGState()
        ctx.move(to: start)
        ctx.addLine(to: end)
        ctx.setStrokeColor(CGColor(red: 0.10, green: 0.11, blue: 0.14, alpha: 1.0))
        ctx.setLineWidth(11)
        ctx.strokePath()

        ctx.move(to: start)
        ctx.addLine(to: end)
        ctx.setStrokeColor(CGColor(red: 0.34, green: 0.37, blue: 0.44, alpha: 1.0))
        ctx.setLineWidth(7)
        ctx.strokePath()

        ctx.move(to: CGPoint(x: start.x + 1.5, y: start.y + 1.5))
        ctx.addLine(to: CGPoint(x: end.x + 1.5, y: end.y + 1.5))
        ctx.setStrokeColor(CGColor(red: 0.78, green: 0.82, blue: 0.88, alpha: 0.75))
        ctx.setLineWidth(2)
        ctx.strokePath()
        ctx.restoreGState()

        let ruby = CGColor(red: 1.0, green: 0.16, blue: 0.24, alpha: 1.0)
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: 12, color: ruby)
        ctx.addEllipse(in: CGRect(x: tip.x - 7, y: tip.y - 7, width: 14, height: 14))
        ctx.setFillColor(ruby)
        ctx.fillPath()
        ctx.restoreGState()

        ctx.addEllipse(in: CGRect(x: tip.x - 3, y: tip.y - 3, width: 6, height: 6))
        ctx.setFillColor(CGColor(red: 1, green: 0.94, blue: 0.95, alpha: 1))
        ctx.fillPath()
        _ = laserColor
    }

    // MARK: - 6. Studio Rocket Pointer

    private static func drawRocketPointer(in ctx: CGContext, noseTip: CGPoint, accentColor: RGBAColor) {
        ctx.saveGState()
        defer { ctx.restoreGState() }

        ctx.translateBy(x: noseTip.x, y: noseTip.y)
        ctx.rotate(by: 0.62)

        let ink = CGColor(red: 0.12, green: 0.13, blue: 0.17, alpha: 1.0)
        let hull = CGColor(red: 0.98, green: 0.98, blue: 1.0, alpha: 1.0)

        let flame = CGMutablePath()
        flame.move(to: CGPoint(x: -7, y: -56))
        flame.addQuadCurve(to: CGPoint(x: 0, y: -78), control: CGPoint(x: -10, y: -68))
        flame.addQuadCurve(to: CGPoint(x: 7, y: -56), control: CGPoint(x: 10, y: -68))
        flame.closeSubpath()
        ctx.addPath(flame)
        ctx.setFillColor(CGColor(red: 1.0, green: 0.68, blue: 0.16, alpha: 0.95))
        ctx.fillPath()

        let leftFin = CGMutablePath()
        leftFin.move(to: CGPoint(x: -11, y: -38))
        leftFin.addLine(to: CGPoint(x: -22, y: -56))
        leftFin.addLine(to: CGPoint(x: -10, y: -54))
        leftFin.closeSubpath()
        let rightFin = CGMutablePath()
        rightFin.move(to: CGPoint(x: 11, y: -38))
        rightFin.addLine(to: CGPoint(x: 22, y: -56))
        rightFin.addLine(to: CGPoint(x: 10, y: -54))
        rightFin.closeSubpath()
        for fin in [leftFin, rightFin] {
            ctx.addPath(fin)
            ctx.setFillColor(accentColor.cgColor)
            ctx.fillPath()
            ctx.addPath(fin)
            ctx.setStrokeColor(ink)
            ctx.setLineWidth(2.2)
            ctx.strokePath()
        }

        let body = CGMutablePath()
        body.move(to: CGPoint(x: 0, y: 0))
        body.addCurve(to: CGPoint(x: 12, y: -34), control1: CGPoint(x: 11, y: -12), control2: CGPoint(x: 14, y: -24))
        body.addLine(to: CGPoint(x: 9, y: -56))
        body.addLine(to: CGPoint(x: -9, y: -56))
        body.addLine(to: CGPoint(x: -12, y: -34))
        body.addCurve(to: CGPoint(x: 0, y: 0), control1: CGPoint(x: -14, y: -24), control2: CGPoint(x: -11, y: -12))
        body.closeSubpath()

        ctx.addPath(body)
        ctx.setFillColor(hull)
        ctx.fillPath()

        ctx.saveGState()
        ctx.addPath(body)
        ctx.clip()
        ctx.setFillColor(accentColor.cgColor)
        ctx.fill(CGRect(x: -16, y: -16, width: 32, height: 18))
        ctx.restoreGState()

        ctx.addPath(body)
        ctx.setStrokeColor(ink)
        ctx.setLineWidth(2.4)
        ctx.strokePath()

        ctx.addEllipse(in: CGRect(x: -6, y: -34, width: 12, height: 12))
        ctx.setFillColor(CGColor(red: 0.24, green: 0.72, blue: 0.98, alpha: 1.0))
        ctx.fillPath()
        ctx.addEllipse(in: CGRect(x: -6, y: -34, width: 12, height: 12))
        ctx.setStrokeColor(ink)
        ctx.setLineWidth(2.0)
        ctx.strokePath()
    }

    // MARK: - 7. Custom Emoji Topper

    private static func drawEmojiTopper(in ctx: CGContext, emoji: String, tip: CGPoint) {
        let display = emoji.isEmpty ? "🦆" : emoji
        let font = NSFont.systemFont(ofSize: 48)
        let attrs: [NSAttributedString.Key: Any] = [.font: font]
        let attrStr = NSAttributedString(string: display, attributes: attrs)
        let size = attrStr.size()

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        attrStr.draw(at: CGPoint(x: tip.x - 4, y: tip.y - size.height + 8))
        NSGraphicsContext.restoreGraphicsState()
    }

    private static func starPath(center: CGPoint, outerRadius: CGFloat, innerRadius: CGFloat, points: Int) -> CGPath {
        let path = CGMutablePath()
        let count = max(points, 3)
        let step = CGFloat.pi / CGFloat(count)
        for i in 0..<(count * 2) {
            let r = i.isMultiple(of: 2) ? outerRadius : innerRadius
            let angle = CGFloat.pi / 2.0 + CGFloat(i) * step
            let p = CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
            if i == 0 {
                path.move(to: p)
            } else {
                path.addLine(to: p)
            }
        }
        path.closeSubpath()
        return path
    }
}
