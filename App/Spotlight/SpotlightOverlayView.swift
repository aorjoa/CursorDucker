import AppKit
import CursorDuckerCore
import QuartzCore

/// Ultra-fast 120 Hz theatrical Spotlight overlay.
/// Instead of rebuilding full-screen even-odd `CGPath`s and Gaussian shadow blurs on every mouse pixel,
/// this bakes ONE compact feathered cutout sprite whenever Spotlight settings change, and frames it
/// with 4 solid GPU `CALayer` bands (top, bottom, left, right) whose frames update in < 0.05 ms/frame.
@MainActor
public final class SpotlightOverlayView: NSView {
    private struct SpotlightSpriteKey: Equatable {
        let shape: HaloShape
        let diameter: CGFloat
        let dimOpacity: Double
        let featherRadius: CGFloat
        let borderThickness: CGFloat
        let borderColor: RGBAColor
        let scale: CGFloat
    }

    private let fullDimLayer = CALayer()
    private let topBand = CALayer()
    private let bottomBand = CALayer()
    private let leftBand = CALayer()
    private let rightBand = CALayer()
    private let cutoutSpriteLayer = CALayer()

    private var cachedKey: SpotlightSpriteKey?
    private var cachedSpriteSize: CGFloat = 0

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        for sub in [fullDimLayer, topBand, bottomBand, leftBand, rightBand, cutoutSpriteLayer] {
            sub.isHidden = true
            layer?.addSublayer(sub)
        }
        cutoutSpriteLayer.contentsGravity = .resize
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    public override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    public override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        updateBackingScale()
    }

    public func updateBackingScale() {
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        layer?.contentsScale = scale
        cutoutSpriteLayer.contentsScale = scale
        cachedKey = nil
    }

    public func render(
        enabled: Bool,
        isActiveDisplay: Bool,
        pointerPoint: CGPoint?,
        settings: SpotlightSettings
    ) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        guard enabled else {
            clear()
            return
        }

        let dimColor = CGColor(red: 0, green: 0, blue: 0, alpha: settings.dimOpacity)

        if isActiveDisplay, let point = pointerPoint {
            let scale = window?.backingScaleFactor ?? 2.0
            ensureCutoutSprite(settings: settings, scale: scale)

            let cx = DisplayGeometry.pixelAligned(point.x, scale: scale)
            let cy = DisplayGeometry.pixelAligned(point.y, scale: scale)
            let s = cachedSpriteSize
            let half = s / 2.0

            // Exact pixel-aligned sprite box (clamping bands so they never overlap or leave 1px seams)
            let minX = cx - half
            let maxX = cx + half
            let minY = cy - half
            let maxY = cy + half
            let w = bounds.width
            let h = bounds.height

            fullDimLayer.isHidden = true

            cutoutSpriteLayer.isHidden = false
            cutoutSpriteLayer.frame = CGRect(x: minX, y: minY, width: s, height: s)

            // Top band: [0, w] x [maxY, h]
            if maxY < h {
                topBand.isHidden = false
                topBand.backgroundColor = dimColor
                topBand.frame = CGRect(x: 0, y: maxY, width: w, height: max(0, h - maxY))
            } else {
                topBand.isHidden = true
            }

            // Bottom band: [0, w] x [0, minY]
            if minY > 0 {
                bottomBand.isHidden = false
                bottomBand.backgroundColor = dimColor
                bottomBand.frame = CGRect(x: 0, y: 0, width: w, height: max(0, minY))
            } else {
                bottomBand.isHidden = true
            }

            // Left band: [0, minX] x [clampedMinY, clampedMaxY]
            let bandMinY = max(0, minY)
            let bandMaxY = min(h, maxY)
            let bandH = max(0, bandMaxY - bandMinY)

            if minX > 0 && bandH > 0 {
                leftBand.isHidden = false
                leftBand.backgroundColor = dimColor
                leftBand.frame = CGRect(x: 0, y: bandMinY, width: max(0, minX), height: bandH)
            } else {
                leftBand.isHidden = true
            }

            // Right band: [maxX, w] x [clampedMinY, clampedMaxY]
            if maxX < w && bandH > 0 {
                rightBand.isHidden = false
                rightBand.backgroundColor = dimColor
                rightBand.frame = CGRect(x: maxX, y: bandMinY, width: max(0, w - maxX), height: bandH)
            } else {
                rightBand.isHidden = true
            }
        } else if settings.dimAllDisplays {
            cutoutSpriteLayer.isHidden = true
            topBand.isHidden = true
            bottomBand.isHidden = true
            leftBand.isHidden = true
            rightBand.isHidden = true
            fullDimLayer.isHidden = false
            fullDimLayer.backgroundColor = dimColor
            fullDimLayer.frame = bounds
        } else {
            clear()
        }
    }

    public func clear() {
        fullDimLayer.isHidden = true
        topBand.isHidden = true
        bottomBand.isHidden = true
        leftBand.isHidden = true
        rightBand.isHidden = true
        cutoutSpriteLayer.isHidden = true
    }

    // MARK: - Cached Feathered Cutout Sprite Baker (runs ONLY when settings change)

    private func ensureCutoutSprite(settings: SpotlightSettings, scale: CGFloat) {
        let key = SpotlightSpriteKey(
            shape: settings.shape,
            diameter: settings.diameter,
            dimOpacity: settings.dimOpacity,
            featherRadius: settings.featherRadius,
            borderThickness: settings.borderThickness,
            borderColor: settings.borderColor,
            scale: scale
        )
        guard key != cachedKey else { return }
        cachedKey = key

        let pad = ceil(settings.featherRadius * 1.6 + settings.borderThickness + 10.0)
        // Ensure sprite size is an even integer point value so half-offsets stay pixel-snapped
        let rawSize = ceil(settings.diameter + pad * 2.0)
        let spriteSize = rawSize.truncatingRemainder(dividingBy: 2) == 0 ? rawSize : rawSize + 1
        cachedSpriteSize = spriteSize

        let pixelDim = max(Int((spriteSize * scale).rounded()), 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: pixelDim,
            height: pixelDim,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return }

        ctx.scaleBy(x: scale, y: scale)
        ctx.setShouldAntialias(true)
        ctx.setAllowsAntialiasing(true)

        let spriteRect = CGRect(x: 0, y: 0, width: spriteSize, height: spriteSize)
        let center = CGPoint(x: spriteSize / 2.0, y: spriteSize / 2.0)

        // 1. Even-odd dim fill with clear opening
        let maskPath = ShapePathBuilder.spotlightMaskPath(
            bounds: spriteRect,
            cutoutShape: settings.shape,
            center: center,
            diameter: settings.diameter
        )
        ctx.saveGState()
        ctx.addPath(maskPath)
        ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: settings.dimOpacity))
        ctx.fillPath(using: .evenOdd)
        ctx.restoreGState()

        // 2. Soft feathered vignette inward along the opening edge (baked once!)
        if settings.featherRadius > 0.5 {
            let steps = 8
            let maxInset = min(settings.featherRadius, settings.diameter * 0.35)
            for i in 0..<steps {
                let t = CGFloat(i) / CGFloat(steps)
                let ringDiameter = settings.diameter - maxInset * t
                guard ringDiameter > 4 else { break }
                let ringAlpha = settings.dimOpacity * Double(pow(1.0 - t, 2.2)) * 0.22
                let ringPath = ShapePathBuilder.path(for: settings.shape, center: center, diameter: ringDiameter)
                ctx.saveGState()
                ctx.addPath(ringPath)
                ctx.setLineWidth(max(maxInset / CGFloat(steps) * 1.8, 1.5))
                ctx.setStrokeColor(CGColor(red: 0, green: 0, blue: 0, alpha: ringAlpha))
                ctx.strokePath()
                ctx.restoreGState()
            }
        }

        // 3. Optional subtle border rim
        if settings.borderThickness > 0 {
            let rimPath = ShapePathBuilder.path(for: settings.shape, center: center, diameter: settings.diameter)
            ctx.saveGState()
            ctx.addPath(rimPath)
            ctx.setLineWidth(settings.borderThickness)
            ctx.setLineJoin(.round)
            ctx.setStrokeColor(settings.borderColor.cgColor)
            ctx.strokePath()
            ctx.restoreGState()
        }

        if let image = ctx.makeImage() {
            cutoutSpriteLayer.contentsScale = scale
            cutoutSpriteLayer.contents = image
        }
    }
}
