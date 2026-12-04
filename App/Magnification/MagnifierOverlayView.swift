import AppKit
import CursorDuckerCore
import QuartzCore

/// Zero-copy GPU magnification overlay rendering either a pointer-following lens
/// (circle or rounded square, with custom border and optional surrounding dim)
/// or full-screen zoom directly from a live `IOSurface` using `CALayer.contentsRect`.
@MainActor
public final class MagnifierOverlayView: NSView {
    private struct LensMaskCacheKey: Equatable {
        let mode: MagnificationMode
        let shape: MagnifierLensShape
        let diameter: CGFloat
        let borderThickness: CGFloat
        let borderColor: RGBAColor
    }

    private let surroundingDimLayer = CAShapeLayer()
    private let lensContainerLayer = CALayer()
    private let zoomedImageLayer = CALayer()
    private let lensMaskLayer = CAShapeLayer()
    private let borderLayer = CAShapeLayer()

    private var cachedLensKey: LensMaskCacheKey?
    private var retainedFrame: CapturedDisplayFrame?

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        surroundingDimLayer.fillRule = .evenOdd
        surroundingDimLayer.isHidden = true

        lensContainerLayer.isHidden = true
        lensContainerLayer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        lensContainerLayer.mask = lensMaskLayer
        lensContainerLayer.addSublayer(zoomedImageLayer)

        zoomedImageLayer.contentsGravity = .resize
        zoomedImageLayer.magnificationFilter = .linear

        borderLayer.fillColor = nil
        borderLayer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        borderLayer.isHidden = true

        layer?.addSublayer(surroundingDimLayer)
        layer?.addSublayer(lensContainerLayer)
        layer?.addSublayer(borderLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    public override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    public func render(
        enabled: Bool,
        pointerPoint: CGPoint?,
        capturedFrame: CapturedDisplayFrame?,
        settings: MagnificationSettings
    ) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        guard enabled, let point = pointerPoint, let frame = capturedFrame, let surface = frame.ioSurface else {
            clear()
            return
        }

        // Keep strong reference to current CVPixelBuffer while its IOSurface is displayed.
        retainedFrame = frame

        let scale = window?.backingScaleFactor ?? 2.0
        layer?.contentsScale = scale
        zoomedImageLayer.contentsScale = scale
        borderLayer.contentsScale = scale
        surroundingDimLayer.contentsScale = scale

        guard bounds.width > 0, bounds.height > 0 else {
            clear()
            return
        }

        zoomedImageLayer.contents = surface

        switch settings.mode {
        case .lens:
            let diameter = settings.lensDiameter
            let cropInPts = DisplayGeometry.captureCropRect(
                centerLocalPoint: point,
                displaySize: bounds.size,
                lensDiameter: diameter,
                zoomFactor: settings.zoomFactor
            )

            // Normalized [0...1] top-left origin contentsRect for zero-copy GPU crop & zoom!
            let normRect = CGRect(
                x: cropInPts.origin.x / bounds.width,
                y: cropInPts.origin.y / bounds.height,
                width: cropInPts.width / bounds.width,
                height: cropInPts.height / bounds.height
            )
            zoomedImageLayer.contentsRect = normRect

            updateCachedLensGeometryIfNeeded(settings: settings)

            let alignedPoint = CGPoint(
                x: DisplayGeometry.pixelAligned(point.x, scale: scale),
                y: DisplayGeometry.pixelAligned(point.y, scale: scale)
            )
            lensContainerLayer.isHidden = false
            lensContainerLayer.position = alignedPoint
            zoomedImageLayer.frame = CGRect(x: 0, y: 0, width: diameter, height: diameter)

            if settings.borderThickness > 0 {
                borderLayer.isHidden = false
                borderLayer.position = alignedPoint
            } else {
                borderLayer.isHidden = true
            }

            if settings.dimSurrounding {
                let haloShape: HaloShape = settings.lensShape == .circle ? .circle : .roundedSquare
                surroundingDimLayer.isHidden = false
                surroundingDimLayer.fillColor = NSColor.black.withAlphaComponent(settings.surroundingDimOpacity).cgColor
                surroundingDimLayer.path = ShapePathBuilder.spotlightMaskPath(
                    bounds: bounds,
                    cutoutShape: haloShape,
                    center: alignedPoint,
                    diameter: diameter
                )
            } else {
                surroundingDimLayer.isHidden = true
                surroundingDimLayer.path = nil
            }

        case .fullScreen:
            let cropW = bounds.width / max(settings.zoomFactor, 1.0)
            let cropH = bounds.height / max(settings.zoomFactor, 1.0)
            let topLeftCenterY = bounds.height - point.y
            let rawX = point.x - cropW / 2.0
            let rawY = topLeftCenterY - cropH / 2.0
            let clampedX = min(max(rawX, 0), max(0, bounds.width - cropW))
            let clampedY = min(max(rawY, 0), max(0, bounds.height - cropH))

            zoomedImageLayer.contentsRect = CGRect(
                x: clampedX / bounds.width,
                y: clampedY / bounds.height,
                width: cropW / bounds.width,
                height: cropH / bounds.height
            )

            surroundingDimLayer.isHidden = true
            borderLayer.isHidden = true
            lensContainerLayer.isHidden = false
            lensContainerLayer.bounds = bounds
            lensContainerLayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
            lensMaskLayer.path = CGPath(rect: bounds, transform: nil)
            zoomedImageLayer.frame = bounds
            cachedLensKey = nil
        }
    }

    public func clear() {
        retainedFrame = nil
        surroundingDimLayer.isHidden = true
        surroundingDimLayer.path = nil
        lensContainerLayer.isHidden = true
        zoomedImageLayer.contents = nil
        borderLayer.isHidden = true
    }

    private func updateCachedLensGeometryIfNeeded(settings: MagnificationSettings) {
        let key = LensMaskCacheKey(
            mode: settings.mode,
            shape: settings.lensShape,
            diameter: settings.lensDiameter,
            borderThickness: settings.borderThickness,
            borderColor: settings.borderColor
        )
        guard key != cachedLensKey else { return }
        cachedLensKey = key

        let diameter = settings.lensDiameter
        let haloShape: HaloShape = settings.lensShape == .circle ? .circle : .roundedSquare
        let localCenter = CGPoint(x: diameter / 2.0, y: diameter / 2.0)
        let shapePath = ShapePathBuilder.path(for: haloShape, center: localCenter, diameter: diameter)

        lensContainerLayer.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
        lensMaskLayer.path = shapePath

        borderLayer.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
        borderLayer.path = shapePath
        borderLayer.lineWidth = settings.borderThickness
        borderLayer.strokeColor = settings.borderColor.cgColor
    }
}
