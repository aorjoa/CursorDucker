import AppKit
import CursorDuckerCore
import QuartzCore

/// Ultra-smooth 120 Hz pointer halo & click feedback view.
/// Pre-renders the multi-layer studio halo (inner tint, contrast rim, ambient bloom, solid or
/// two-tone gradient ring) ONCE into a native-DPI Retina sprite whenever settings change.
/// During cursor motion, only updates GPU `position` and `CATransform3D` click-squeeze scale
/// — zero per-frame `CGPath` rebuilding or offscreen shadow rasterization.
@MainActor
public final class PointerHaloView: NSView {
    private struct HaloSpriteCacheKey: Equatable {
        let shape: HaloShape
        let visualStyle: HaloVisualStyle
        let diameter: CGFloat
        let outlineThickness: CGFloat
        let color: RGBAColor
        let gradientEndColor: RGBAColor
        let innerFillOpacity: Double
        let glowRadius: CGFloat
        let contrastRim: Bool
        let scale: CGFloat
    }

    private struct FunPointerCacheKey: Equatable {
        let style: FunPointerStyle
        let scaleFactor: CGFloat
        let showStick: Bool
        let color: RGBAColor
        let customEmoji: String
        let scale: CGFloat
    }

    private let clickContainerLayer = CALayer()
    private let haloSpriteLayer = CALayer()
    private let funPointerLayer = CALayer()
    private let liveResizeContainerLayer = CALayer()
    private let liveFillLayer = CAShapeLayer()
    private let liveContrastLayer = CAShapeLayer()
    private let liveGlowLayer = CAShapeLayer()
    private let liveStrokeLayer = CAShapeLayer()
    private var ringLayerPool: [CAShapeLayer] = []
    private var lastVisibleState: Bool = false
    private var cachedKey: HaloSpriteCacheKey?
    private var cachedFunKey: FunPointerCacheKey?
    private var cachedSpriteSize: CGFloat = 0

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        haloSpriteLayer.opacity = 0
        haloSpriteLayer.isHidden = true
        haloSpriteLayer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        haloSpriteLayer.contentsGravity = .resize

        funPointerLayer.opacity = 0
        funPointerLayer.isHidden = true
        funPointerLayer.contentsGravity = .resize

        liveResizeContainerLayer.isHidden = true
        liveFillLayer.strokeColor = nil
        liveContrastLayer.fillColor = nil
        liveContrastLayer.lineJoin = .round
        liveContrastLayer.lineCap = .round
        liveGlowLayer.fillColor = nil
        liveGlowLayer.lineJoin = .round
        liveGlowLayer.lineCap = .round
        liveStrokeLayer.fillColor = nil
        liveStrokeLayer.lineJoin = .round
        liveStrokeLayer.lineCap = .round
        liveResizeContainerLayer.addSublayer(liveFillLayer)
        liveResizeContainerLayer.addSublayer(liveContrastLayer)
        liveResizeContainerLayer.addSublayer(liveGlowLayer)
        liveResizeContainerLayer.addSublayer(liveStrokeLayer)

        layer?.addSublayer(clickContainerLayer)
        layer?.addSublayer(haloSpriteLayer)
        layer?.addSublayer(funPointerLayer)
        layer?.addSublayer(liveResizeContainerLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    public override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    public override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        clickContainerLayer.frame = bounds
        liveResizeContainerLayer.frame = bounds
        CATransaction.commit()
    }

    public override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        updateBackingScale()
    }

    public func updateBackingScale() {
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        layer?.contentsScale = scale
        haloSpriteLayer.contentsScale = scale
        funPointerLayer.contentsScale = scale
        liveResizeContainerLayer.contentsScale = scale
        liveFillLayer.contentsScale = scale
        liveContrastLayer.contentsScale = scale
        liveGlowLayer.contentsScale = scale
        liveStrokeLayer.contentsScale = scale
        clickContainerLayer.contentsScale = scale
        for ring in ringLayerPool {
            ring.contentsScale = scale
        }
        // Force sprite re-bake at the new display DPI
        cachedKey = nil
        cachedFunKey = nil
    }

    /// Zero-allocation 120 Hz vector rendering for the live `⌘ + ⇧` width/height drag-to-expand gesture.
    /// Avoids re-baking large Retina bitmaps while width and height change every frame.
    public func renderLiveResize(
        rect: CGRect,
        haloSettings: HaloSettings
    ) {
        let scale = window?.backingScaleFactor ?? 2.0

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        lastVisibleState = false
        haloSpriteLayer.removeAllAnimations()
        haloSpriteLayer.isHidden = true
        haloSpriteLayer.opacity = 0
        funPointerLayer.removeAllAnimations()
        funPointerLayer.isHidden = true
        funPointerLayer.opacity = 0

        liveResizeContainerLayer.isHidden = false
        liveResizeContainerLayer.frame = bounds
        liveResizeContainerLayer.opacity = Float(haloSettings.opacity)

        let alignedRect = CGRect(
            x: DisplayGeometry.pixelAligned(rect.origin.x, scale: scale),
            y: DisplayGeometry.pixelAligned(rect.origin.y, scale: scale),
            width: DisplayGeometry.pixelAligned(rect.width, scale: scale),
            height: DisplayGeometry.pixelAligned(rect.height, scale: scale)
        )
        let path = ShapePathBuilder.path(
            for: haloSettings.shape,
            in: alignedRect
        )

        let effectiveFill = haloSettings.visualStyle == .crispRing ? 0.0 : haloSettings.innerFillOpacity
        if effectiveFill > 0.005 {
            liveFillLayer.isHidden = false
            liveFillLayer.path = path
            liveFillLayer.fillColor = haloSettings.color.withAlpha(effectiveFill).cgColor
        } else {
            liveFillLayer.isHidden = true
            liveFillLayer.path = nil
        }

        if haloSettings.contrastRim {
            liveContrastLayer.isHidden = false
            liveContrastLayer.path = path
            liveContrastLayer.lineWidth = haloSettings.outlineThickness + 2.2
            liveContrastLayer.strokeColor = CGColor(red: 0, green: 0, blue: 0, alpha: 0.28)
        } else {
            liveContrastLayer.isHidden = true
            liveContrastLayer.path = nil
        }

        if haloSettings.glowRadius > 0.5 {
            liveGlowLayer.isHidden = false
            liveGlowLayer.path = path
            liveGlowLayer.lineWidth = haloSettings.outlineThickness + min(haloSettings.glowRadius * 0.9, 12.0)
            liveGlowLayer.strokeColor = haloSettings.color.withAlpha(0.26).cgColor
        } else {
            liveGlowLayer.isHidden = true
            liveGlowLayer.path = nil
        }

        liveStrokeLayer.isHidden = false
        liveStrokeLayer.path = path
        liveStrokeLayer.lineWidth = haloSettings.outlineThickness
        liveStrokeLayer.strokeColor = haloSettings.color.cgColor
    }

    /// Zero-allocation 120 Hz vector rendering for the live `Fn + ⌃` tapered presenter callout arrow.
    public func renderLiveArrow(
        from startPoint: CGPoint,
        to endPoint: CGPoint,
        haloSettings: HaloSettings
    ) {
        let scale = window?.backingScaleFactor ?? 2.0

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        lastVisibleState = false
        haloSpriteLayer.removeAllAnimations()
        haloSpriteLayer.isHidden = true
        haloSpriteLayer.opacity = 0
        funPointerLayer.removeAllAnimations()
        funPointerLayer.isHidden = true
        funPointerLayer.opacity = 0

        let alignedStart = CGPoint(
            x: DisplayGeometry.pixelAligned(startPoint.x, scale: scale),
            y: DisplayGeometry.pixelAligned(startPoint.y, scale: scale)
        )
        let alignedEnd = CGPoint(
            x: DisplayGeometry.pixelAligned(endPoint.x, scale: scale),
            y: DisplayGeometry.pixelAligned(endPoint.y, scale: scale)
        )

        guard let arrow = ShapePathBuilder.taperedArrowPaths(from: alignedStart, to: alignedEnd) else {
            liveResizeContainerLayer.isHidden = true
            return
        }

        let strokePath = CGMutablePath()
        strokePath.addPath(arrow.shaft)
        strokePath.addPath(arrow.head)

        liveResizeContainerLayer.isHidden = false
        liveResizeContainerLayer.frame = bounds
        liveResizeContainerLayer.opacity = Float(haloSettings.opacity)

        // Subtle translucent interior wash keeps underlying slides/code legible while making the tapered shaft pop
        let fillAlpha = max(haloSettings.innerFillOpacity, 0.14)
        liveFillLayer.isHidden = false
        liveFillLayer.path = arrow.shaft
        liveFillLayer.fillColor = haloSettings.color.withAlpha(fillAlpha).cgColor

        let strokeWidth = max(haloSettings.outlineThickness, 3.5)

        if haloSettings.contrastRim {
            liveContrastLayer.isHidden = false
            liveContrastLayer.path = strokePath
            liveContrastLayer.lineWidth = strokeWidth + 2.4
            liveContrastLayer.strokeColor = CGColor(red: 0, green: 0, blue: 0, alpha: 0.30)
        } else {
            liveContrastLayer.isHidden = true
            liveContrastLayer.path = nil
        }

        if haloSettings.glowRadius > 0.5 {
            liveGlowLayer.isHidden = false
            liveGlowLayer.path = strokePath
            liveGlowLayer.lineWidth = strokeWidth + min(haloSettings.glowRadius * 0.85, 11.0)
            liveGlowLayer.strokeColor = haloSettings.color.withAlpha(0.24).cgColor
        } else {
            liveGlowLayer.isHidden = true
            liveGlowLayer.path = nil
        }

        liveStrokeLayer.isHidden = false
        liveStrokeLayer.path = strokePath
        liveStrokeLayer.lineWidth = strokeWidth
        liveStrokeLayer.strokeColor = haloSettings.color.cgColor
    }

    public func render(
        haloVisible: Bool,
        pointerPoint: CGPoint?,
        haloSettings: HaloSettings,
        clickBursts: [ClickBurst],
        now: TimeInterval,
        reducedMotion: Bool
    ) {
        let scale = window?.backingScaleFactor ?? 2.0
        let showRing = haloSettings.funPointer == .none || haloSettings.showHaloWithFunPointer
        let showFun = haloSettings.funPointer != .none

        // Smooth fade-in / fade-out when showing or idle-hiding
        if haloVisible != lastVisibleState {
            lastVisibleState = haloVisible
            let duration = reducedMotion ? 0.08 : (haloVisible ? 0.11 : 0.20)
            let timing = CAMediaTimingFunction(name: .easeOut)

            if showRing {
                let fadeAnim = CABasicAnimation(keyPath: "opacity")
                fadeAnim.fromValue = haloSpriteLayer.presentation()?.opacity ?? haloSpriteLayer.opacity
                fadeAnim.toValue = haloVisible ? Float(haloSettings.opacity) : 0.0
                fadeAnim.duration = duration
                fadeAnim.timingFunction = timing
                haloSpriteLayer.removeAnimation(forKey: "haloVisibilityFade")
                haloSpriteLayer.add(fadeAnim, forKey: "haloVisibilityFade")
                if haloVisible { haloSpriteLayer.isHidden = false }
                haloSpriteLayer.opacity = haloVisible ? Float(haloSettings.opacity) : 0.0
            }

            if showFun {
                let funFade = CABasicAnimation(keyPath: "opacity")
                funFade.fromValue = funPointerLayer.presentation()?.opacity ?? funPointerLayer.opacity
                funFade.toValue = haloVisible ? Float(haloSettings.opacity) : 0.0
                funFade.duration = duration
                funFade.timingFunction = timing
                funPointerLayer.removeAnimation(forKey: "funVisibilityFade")
                funPointerLayer.add(funFade, forKey: "funVisibilityFade")
                if haloVisible { funPointerLayer.isHidden = false }
                funPointerLayer.opacity = haloVisible ? Float(haloSettings.opacity) : 0.0
            }
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        liveResizeContainerLayer.isHidden = true

        if haloVisible, let point = pointerPoint {
            let alignedPoint = CGPoint(
                x: DisplayGeometry.pixelAligned(point.x, scale: scale),
                y: DisplayGeometry.pixelAligned(point.y, scale: scale)
            )

            let latestElapsed = clickBursts.map { now - $0.startTime }.min() ?? 1.0
            let squeeze = ShapePathBuilder.clickSqueezeScale(
                sinceClickElapsed: latestElapsed,
                reducedMotion: reducedMotion
            )

            if showRing {
                ensureHaloSprite(settings: haloSettings, scale: scale)
                haloSpriteLayer.isHidden = false
                haloSpriteLayer.opacity = Float(haloSettings.opacity)
                haloSpriteLayer.position = alignedPoint
                haloSpriteLayer.transform = abs(squeeze - 1.0) > 0.001
                    ? CATransform3DMakeScale(squeeze, squeeze, 1.0)
                    : CATransform3DIdentity
            } else {
                haloSpriteLayer.isHidden = true
                haloSpriteLayer.opacity = 0
            }

            if showFun {
                ensureFunPointerSprite(settings: haloSettings, scale: scale)
                let nodAngle = ShapePathBuilder.clickNodAngleRadians(
                    sinceClickElapsed: latestElapsed,
                    reducedMotion: reducedMotion
                )
                funPointerLayer.isHidden = false
                funPointerLayer.opacity = Float(haloSettings.opacity)
                funPointerLayer.position = alignedPoint
                if abs(nodAngle) > 0.001 || abs(squeeze - 1.0) > 0.001 {
                    let scaleT = CATransform3DMakeScale(squeeze, squeeze, 1.0)
                    let rotT = CATransform3DMakeRotation(nodAngle, 0, 0, 1)
                    funPointerLayer.transform = CATransform3DConcat(scaleT, rotT)
                } else {
                    funPointerLayer.transform = CATransform3DIdentity
                }
            } else {
                funPointerLayer.isHidden = true
                funPointerLayer.opacity = 0
            }
        } else if !haloVisible {
            if haloSpriteLayer.opacity <= 0.01 {
                haloSpriteLayer.isHidden = true
            }
            if funPointerLayer.opacity <= 0.01 {
                funPointerLayer.isHidden = true
            }
        }

        // Fast click burst rings (no expensive per-frame Gaussian shadowRadius blur)
        var usedRingCount = 0
        for burst in clickBursts {
            let progress = burst.progress(at: now)
            let rings = ShapePathBuilder.clickRings(
                kind: burst.kind,
                baseDiameter: haloSettings.diameter,
                outlineThickness: haloSettings.outlineThickness,
                progress: progress,
                reducedMotion: reducedMotion
            )
            let baseColor = burst.kind == .primary
                ? haloSettings.primaryClickColor
                : haloSettings.secondaryClickColor

            for spec in rings {
                let ringPath = ShapePathBuilder.path(
                    for: haloSettings.shape,
                    center: burst.localPoint,
                    diameter: spec.diameter
                )

                // Soft lightweight bloom halo behind click ring (zero Gaussian blur cost)
                let glowLayer = dequeueRingLayer(at: usedRingCount, scale: scale)
                usedRingCount += 1
                glowLayer.isHidden = false
                glowLayer.path = ringPath
                glowLayer.strokeColor = baseColor.withAlpha(spec.opacity * haloSettings.opacity * 0.28).cgColor
                glowLayer.lineWidth = spec.lineWidth + 5.0
                glowLayer.lineDashPattern = nil

                let ringLayer = dequeueRingLayer(at: usedRingCount, scale: scale)
                usedRingCount += 1
                ringLayer.isHidden = false
                ringLayer.path = ringPath
                ringLayer.strokeColor = baseColor.withAlpha(spec.opacity * haloSettings.opacity).cgColor
                ringLayer.lineWidth = spec.lineWidth
                ringLayer.lineDashPattern = spec.dashPattern.isEmpty
                    ? nil
                    : spec.dashPattern.map { NSNumber(value: Double($0)) }
            }
        }

        if usedRingCount < ringLayerPool.count {
            for idx in usedRingCount..<ringLayerPool.count {
                ringLayerPool[idx].isHidden = true
                ringLayerPool[idx].path = nil
            }
        }
    }

    public func clearAll() {
        lastVisibleState = false
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        haloSpriteLayer.removeAllAnimations()
        haloSpriteLayer.opacity = 0
        haloSpriteLayer.isHidden = true
        haloSpriteLayer.transform = CATransform3DIdentity
        funPointerLayer.removeAllAnimations()
        funPointerLayer.opacity = 0
        funPointerLayer.isHidden = true
        funPointerLayer.transform = CATransform3DIdentity
        liveResizeContainerLayer.isHidden = true
        liveFillLayer.path = nil
        liveContrastLayer.path = nil
        liveGlowLayer.path = nil
        liveStrokeLayer.path = nil
        for ring in ringLayerPool {
            ring.isHidden = true
            ring.path = nil
        }
        CATransaction.commit()
    }

    // MARK: - Cached Retina Halo Sprite Baker (runs ONLY when appearance changes)

    private func ensureHaloSprite(settings: HaloSettings, scale: CGFloat) {
        let key = HaloSpriteCacheKey(
            shape: settings.shape,
            visualStyle: settings.visualStyle,
            diameter: settings.diameter,
            outlineThickness: settings.outlineThickness,
            color: settings.color,
            gradientEndColor: settings.gradientEndColor,
            innerFillOpacity: settings.innerFillOpacity,
            glowRadius: settings.glowRadius,
            contrastRim: settings.contrastRim,
            scale: scale
        )
        guard key != cachedKey else { return }
        cachedKey = key

        let padding = ceil(settings.glowRadius * 2.4 + settings.outlineThickness + 8.0)
        let spritePoints = ceil(settings.diameter + padding * 2.0)
        cachedSpriteSize = spritePoints

        let pixelDim = max(Int((spritePoints * scale).rounded()), 2)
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

        let center = CGPoint(x: spritePoints / 2.0, y: spritePoints / 2.0)
        let path = ShapePathBuilder.path(
            for: settings.shape,
            center: center,
            diameter: settings.diameter
        )

        // 1. Subtle translucent inner wash (keeps center text sharp & readable)
        let effectiveFill = settings.visualStyle == .crispRing ? 0.0 : settings.innerFillOpacity
        if effectiveFill > 0.005 {
            ctx.saveGState()
            ctx.addPath(path)
            ctx.setFillColor(settings.color.withAlpha(effectiveFill).cgColor)
            ctx.fillPath()
            ctx.restoreGState()
        }

        // 2. High-contrast subtle dark hairline rim (pops on bright white slides)
        if settings.contrastRim {
            ctx.saveGState()
            ctx.addPath(path)
            ctx.setLineWidth(settings.outlineThickness + 2.2)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.setStrokeColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.28))
            ctx.strokePath()
            ctx.restoreGState()
        }

        // 3. Soft outer ambient bloom (baked ONCE here, zero runtime blur!)
        if settings.glowRadius > 0.5 {
            ctx.saveGState()
            ctx.setShadow(
                offset: .zero,
                blur: settings.glowRadius,
                color: settings.color.withAlpha(0.75).cgColor
            )
            ctx.addPath(path)
            ctx.setLineWidth(settings.outlineThickness)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.setStrokeColor(settings.color.withAlpha(0.85).cgColor)
            ctx.strokePath()
            ctx.restoreGState()
        }

        // 4. Primary crisp stroke (solid or two-tone studio gradient ring)
        ctx.saveGState()
        ctx.setLineWidth(settings.outlineThickness)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        if settings.visualStyle == .gradientRing {
            ctx.addPath(path)
            ctx.replacePathWithStrokedPath()
            ctx.clip()
            let colors = [settings.color.cgColor, settings.gradientEndColor.cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0, 1]) {
                let r = settings.diameter / 2.0 + settings.outlineThickness
                ctx.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: center.x - r, y: center.y + r),
                    end: CGPoint(x: center.x + r, y: center.y - r),
                    options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
                )
            }
        } else {
            ctx.addPath(path)
            ctx.setStrokeColor(settings.color.cgColor)
            ctx.strokePath()
        }
        ctx.restoreGState()

        if let spriteImage = ctx.makeImage() {
            haloSpriteLayer.bounds = CGRect(x: 0, y: 0, width: spritePoints, height: spritePoints)
            haloSpriteLayer.contentsScale = scale
            haloSpriteLayer.contents = spriteImage
        }
    }

    private func ensureFunPointerSprite(settings: HaloSettings, scale: CGFloat) {
        let key = FunPointerCacheKey(
            style: settings.funPointer,
            scaleFactor: settings.funPointerScale,
            showStick: settings.showPointerStick,
            color: settings.color,
            customEmoji: settings.customPointerEmoji,
            scale: scale
        )
        guard key != cachedFunKey else { return }
        cachedFunKey = key

        guard let sprite = FunPointerRenderer.makeSprite(
            style: settings.funPointer,
            scaleFactor: settings.funPointerScale,
            showStick: settings.showPointerStick,
            accentColor: settings.color,
            customEmoji: settings.customPointerEmoji,
            backingScale: scale
        ) else {
            funPointerLayer.contents = nil
            funPointerLayer.isHidden = true
            return
        }

        funPointerLayer.anchorPoint = sprite.hotspotAnchorPoint
        funPointerLayer.bounds = CGRect(origin: .zero, size: sprite.logicalSize)
        funPointerLayer.contentsScale = scale
        funPointerLayer.contents = sprite.image
    }

    private func dequeueRingLayer(at index: Int, scale: CGFloat) -> CAShapeLayer {
        if index < ringLayerPool.count {
            let layer = ringLayerPool[index]
            layer.contentsScale = scale
            return layer
        }
        let layer = CAShapeLayer()
        layer.fillColor = nil
        layer.lineCap = .round
        layer.lineJoin = .round
        layer.contentsScale = scale
        clickContainerLayer.addSublayer(layer)
        ringLayerPool.append(layer)
        return layer
    }
}
