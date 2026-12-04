import AppKit
import CursorDuckerCore
import SwiftUI

/// Interactive Light/Dark live stage preview for Pointer Highlighter settings.
/// Move your mouse over the stage to feel live tracking, or click Primary / Secondary buttons.
struct HaloPreviewView: View {
    let settings: HaloSettings

    @State private var darkStage: Bool = true
    @State private var hoverPoint: CGPoint?
    @State private var activeBurst: PreviewBurst?

    private struct PreviewBurst {
        let kind: ClickKind
        let point: CGPoint
        let startTime: TimeInterval
        let duration: TimeInterval
    }

    private var effectiveReducedMotion: Bool {
        settings.useStationaryClickIndicator || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    var body: some View {
        VStack(spacing: 10) {
            ZStack(alignment: .topTrailing) {
                TimelineView(.animation(paused: activeBurst == nil)) { context in
                    let currentTime = context.date.timeIntervalSinceReferenceDate
                    Canvas { ctx, size in
                        let stageCenter = CGPoint(x: size.width / 2, y: size.height / 2)
                        let pointerCenter = hoverPoint ?? stageCenter

                        drawMockStageBackground(ctx: &ctx, size: size, dark: darkStage)

                        // Compute tactile click squeeze
                        let squeeze: CGFloat
                        if let burst = activeBurst {
                            squeeze = ShapePathBuilder.clickSqueezeScale(
                                sinceClickElapsed: currentTime - burst.startTime,
                                reducedMotion: effectiveReducedMotion
                            )
                        } else {
                            squeeze = 1.0
                        }

                        // Draw anchored click ripples
                        if let burst = activeBurst {
                            let progress = min(max((currentTime - burst.startTime) / burst.duration, 0), 1)
                            if progress < 1.0 {
                                let rings = ShapePathBuilder.clickRings(
                                    kind: burst.kind,
                                    baseDiameter: settings.diameter,
                                    outlineThickness: settings.outlineThickness,
                                    progress: progress,
                                    reducedMotion: effectiveReducedMotion
                                )
                                let baseColor = burst.kind == .primary
                                    ? settings.primaryClickColor
                                    : settings.secondaryClickColor
                                for ring in rings {
                                    let cgPath = ShapePathBuilder.path(
                                        for: settings.shape,
                                        center: burst.point,
                                        diameter: ring.diameter
                                    )
                                    ctx.drawLayer { layerCtx in
                                        layerCtx.addFilter(.shadow(
                                            color: baseColor.swiftUIColor.opacity(ring.opacity * 0.65),
                                            radius: effectiveReducedMotion ? 3 : 7
                                        ))
                                        layerCtx.stroke(
                                            Path(cgPath),
                                            with: .color(baseColor.swiftUIColor.opacity(ring.opacity * settings.opacity)),
                                            style: StrokeStyle(
                                                lineWidth: ring.lineWidth,
                                                lineCap: .round,
                                                lineJoin: .round,
                                                dash: ring.dashPattern
                                            )
                                        )
                                    }
                                }
                            }
                        }

                        // Draw multi-layer studio halo (when Halo Only or Show Halo with Fun Pointer)
                        let showRing = settings.funPointer == .none || settings.showHaloWithFunPointer
                        if showRing {
                            let effectiveDiameter = settings.diameter * squeeze
                            let haloCGPath = ShapePathBuilder.path(
                                for: settings.shape,
                                center: pointerCenter,
                                diameter: effectiveDiameter
                            )
                            let haloPath = Path(haloCGPath)

                            let fillAlpha = settings.visualStyle == .crispRing ? 0.0 : settings.innerFillOpacity
                            if fillAlpha > 0.005 {
                                ctx.fill(
                                    haloPath,
                                    with: .color(settings.color.swiftUIColor.opacity(fillAlpha * settings.opacity))
                                )
                            }

                            if settings.contrastRim {
                                ctx.stroke(
                                    haloPath,
                                    with: .color(Color.black.opacity(0.28 * settings.opacity)),
                                    style: StrokeStyle(
                                        lineWidth: settings.outlineThickness + 2.2,
                                        lineCap: .round,
                                        lineJoin: .round
                                    )
                                )
                            }

                            ctx.drawLayer { layerCtx in
                                if settings.glowRadius > 0.5 {
                                    layerCtx.addFilter(.shadow(
                                        color: settings.color.swiftUIColor.opacity(0.75 * settings.opacity),
                                        radius: settings.glowRadius * 0.65
                                    ))
                                }

                                let strokeStyle = StrokeStyle(
                                    lineWidth: settings.outlineThickness,
                                    lineCap: .round,
                                    lineJoin: .round
                                )

                                if settings.visualStyle == .gradientRing {
                                    let radius = effectiveDiameter / 2.0
                                    let grad = Gradient(colors: [
                                        settings.color.swiftUIColor.opacity(settings.opacity),
                                        settings.gradientEndColor.swiftUIColor.opacity(settings.opacity)
                                    ])
                                    layerCtx.stroke(
                                        haloPath,
                                        with: .linearGradient(
                                            grad,
                                            startPoint: CGPoint(x: pointerCenter.x - radius, y: pointerCenter.y - radius),
                                            endPoint: CGPoint(x: pointerCenter.x + radius, y: pointerCenter.y + radius)
                                        ),
                                        style: strokeStyle
                                    )
                                } else {
                                    layerCtx.stroke(
                                        haloPath,
                                        with: .color(settings.color.swiftUIColor.opacity(settings.opacity)),
                                        style: strokeStyle
                                    )
                                }
                            }
                        }

                        // Draw Fun Pointer sprite aligned right on the exact hotspot tip!
                        if settings.funPointer != .none,
                           let sprite = FunPointerRenderer.makeSprite(
                               style: settings.funPointer,
                               scaleFactor: min(settings.funPointerScale, 1.15) * 0.78,
                               showStick: settings.showPointerStick,
                               accentColor: settings.color,
                               customEmoji: settings.customPointerEmoji,
                               backingScale: 2.0
                           ) {
                            let nodAngle: CGFloat
                            if let burst = activeBurst {
                                nodAngle = ShapePathBuilder.clickNodAngleRadians(
                                    sinceClickElapsed: currentTime - burst.startTime,
                                    reducedMotion: effectiveReducedMotion
                                )
                            } else {
                                nodAngle = 0
                            }
                            let nsImg = NSImage(cgImage: sprite.image, size: sprite.logicalSize)
                            let resolved = ctx.resolve(Image(nsImage: nsImg))
                            // Convert bottom-left anchor to SwiftUI top-left Canvas coordinates
                            let tipOffsetX = sprite.logicalSize.width * sprite.hotspotAnchorPoint.x
                            let tipOffsetY = sprite.logicalSize.height * (1.0 - sprite.hotspotAnchorPoint.y)

                            ctx.drawLayer { layerCtx in
                                layerCtx.opacity = settings.opacity
                                layerCtx.translateBy(x: pointerCenter.x, y: pointerCenter.y)
                                layerCtx.rotate(by: Angle(radians: Double(-nodAngle)))
                                layerCtx.scaleBy(x: squeeze, y: squeeze)
                                let drawRect = CGRect(
                                    x: -tipOffsetX,
                                    y: -tipOffsetY,
                                    width: sprite.logicalSize.width,
                                    height: sprite.logicalSize.height
                                )
                                layerCtx.draw(resolved, in: drawRect)
                            }
                        }

                        // Tiny hotspot indicator dot
                        let dot = Path(ellipseIn: CGRect(x: pointerCenter.x - 1.5, y: pointerCenter.y - 1.5, width: 3, height: 3))
                        ctx.fill(dot, with: .color((darkStage ? Color.white : Color.black).opacity(0.75)))
                    }
                    .onChange(of: currentTime) { newValue in
                        if let burst = activeBurst, (newValue - burst.startTime) >= burst.duration {
                            activeBurst = nil
                        }
                    }
                }
                .frame(height: 176)
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let location):
                        hoverPoint = location
                    case .ended:
                        hoverPoint = nil
                    }
                }
                .onTapGesture {
                    trigger(.primary, at: hoverPoint ?? CGPoint(x: 260, y: 88))
                }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.14), lineWidth: 1)
                )

                // Dark / Light stage switcher overlay pill
                HStack(spacing: 2) {
                    stageToggleButton(title: "Dark", icon: "moon.fill", selected: darkStage) {
                        darkStage = true
                    }
                    stageToggleButton(title: "Light", icon: "sun.max.fill", selected: !darkStage) {
                        darkStage = false
                    }
                }
                .padding(3)
                .background(.ultraThinMaterial)
                .clipShape(Capsule())
                .padding(10)
            }

            HStack(spacing: 10) {
                Text("Move cursor over preview to test")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Spacer()

                Button {
                    trigger(.primary, at: hoverPoint ?? CGPoint(x: 260, y: 88))
                } label: {
                    Label("Primary Click", systemImage: "circle")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button {
                    trigger(.secondary, at: hoverPoint ?? CGPoint(x: 260, y: 88))
                } label: {
                    Label("Secondary Click", systemImage: "circle.circle")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
    }

    private func stageToggleButton(title: String, icon: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10))
                Text(title)
                    .font(.system(size: 10.5, weight: .semibold))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(selected ? Color.accentColor : Color.clear)
            .foregroundColor(selected ? .white : .primary)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func drawMockStageBackground(ctx: inout GraphicsContext, size: CGSize, dark: Bool) {
        let bgRect = CGRect(origin: .zero, size: size)
        if dark {
            let grad = Gradient(colors: [
                Color(red: 0.09, green: 0.10, blue: 0.14),
                Color(red: 0.13, green: 0.15, blue: 0.21)
            ])
            ctx.fill(Path(bgRect), with: .linearGradient(grad, startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
        } else {
            let grad = Gradient(colors: [
                Color(red: 0.98, green: 0.98, blue: 0.99),
                Color(red: 0.93, green: 0.94, blue: 0.97)
            ])
            ctx.fill(Path(bgRect), with: .linearGradient(grad, startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
        }

        // Subtle architectural dot grid
        let step: CGFloat = 22
        let dotColor = (dark ? Color.white : Color.black).opacity(dark ? 0.08 : 0.07)
        for x in stride(from: 14, to: size.width, by: step) {
            for y in stride(from: 14, to: size.height, by: step) {
                ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1.5, height: 1.5)), with: .color(dotColor))
            }
        }

        // Mock slide / code card right in the center so users verify text legibility under the halo
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let cardRect = CGRect(x: center.x - 138, y: center.y - 44, width: 276, height: 88)
        ctx.fill(
            Path(roundedRect: cardRect, cornerRadius: 10),
            with: .color(dark ? Color.white.opacity(0.06) : Color.white.opacity(0.92))
        )
        ctx.stroke(
            Path(roundedRect: cardRect, cornerRadius: 10),
            with: .color(dark ? Color.white.opacity(0.12) : Color.black.opacity(0.08)),
            lineWidth: 1
        )

        let titleColor = dark ? Color.white.opacity(0.92) : Color.black.opacity(0.86)
        let subColor = dark ? Color.white.opacity(0.55) : Color.black.opacity(0.50)

        ctx.draw(
            Text(dark ? "func present(at hotspot: CGPoint)" : "Q4 Product Keynote")
                .font(.system(size: 11.5, weight: .semibold, design: dark ? .monospaced : .default))
                .foregroundColor(titleColor),
            at: CGPoint(x: center.x, y: center.y - 22)
        )

        let buttonRect = CGRect(x: center.x - 46, y: center.y - 6, width: 92, height: 26)
        ctx.fill(
            Path(roundedRect: buttonRect, cornerRadius: 7),
            with: .color(Color.accentColor.opacity(dark ? 0.28 : 0.14))
        )
        ctx.stroke(
            Path(roundedRect: buttonRect, cornerRadius: 7),
            with: .color(Color.accentColor.opacity(0.55)),
            lineWidth: 1
        )
        ctx.draw(
            Text("Start Demo")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(titleColor),
            at: CGPoint(x: center.x, y: center.y + 7)
        )

        ctx.draw(
            Text("Center stays sharp & readable")
                .font(.system(size: 9.5))
                .foregroundColor(subColor),
            at: CGPoint(x: center.x, y: center.y + 30)
        )
    }

    private func trigger(_ kind: ClickKind, at point: CGPoint) {
        let duration: TimeInterval = effectiveReducedMotion ? 0.48 : 0.38
        activeBurst = PreviewBurst(
            kind: kind,
            point: point,
            startTime: Date.timeIntervalSinceReferenceDate,
            duration: duration
        )
    }
}

/// Interactive preview for Spotlight settings showing live feathered dimming over a mock slide.
struct SpotlightPreviewView: View {
    let settings: SpotlightSettings
    @State private var hoverPoint: CGPoint?

    var body: some View {
        Canvas { ctx, size in
            let center = hoverPoint ?? CGPoint(x: size.width / 2, y: size.height / 2)
            let bgRect = CGRect(origin: .zero, size: size)

            // Bright slide background underneath spotlight
            let slideGrad = Gradient(colors: [
                Color(red: 0.96, green: 0.97, blue: 1.0),
                Color(red: 0.89, green: 0.92, blue: 0.98)
            ])
            ctx.fill(Path(bgRect), with: .linearGradient(slideGrad, startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))

            // Mock slide content
            let cols = [size.width * 0.24, size.width * 0.5, size.width * 0.76]
            for (idx, x) in cols.enumerated() {
                let box = CGRect(x: x - 48, y: size.height / 2 - 26, width: 96, height: 52)
                ctx.fill(Path(roundedRect: box, cornerRadius: 8), with: .color(.white))
                ctx.draw(
                    Text("Metric \(idx + 1)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.black.opacity(0.8)),
                    at: CGPoint(x: x, y: size.height / 2)
                )
            }

            // Scaled spotlight cutout
            let scaledDiameter = min(settings.diameter * 0.48, size.height * 0.82)
            let maskCG = ShapePathBuilder.spotlightMaskPath(
                bounds: bgRect,
                cutoutShape: settings.shape,
                center: center,
                diameter: scaledDiameter
            )
            ctx.fill(Path(maskCG), with: .color(.black.opacity(settings.dimOpacity)), style: FillStyle(eoFill: true))

            if settings.featherRadius > 0.5 {
                let featherPath = ShapePathBuilder.path(
                    for: settings.shape,
                    center: center,
                    diameter: scaledDiameter + settings.featherRadius * 0.35
                )
                ctx.drawLayer { layerCtx in
                    layerCtx.addFilter(.shadow(color: .black.opacity(settings.dimOpacity), radius: settings.featherRadius * 0.45))
                    layerCtx.stroke(
                        Path(featherPath),
                        with: .color(.black.opacity(settings.dimOpacity * 0.35)),
                        lineWidth: max(settings.featherRadius * 0.3, 2)
                    )
                }
            }

            if settings.borderThickness > 0 {
                let borderPath = ShapePathBuilder.path(for: settings.shape, center: center, diameter: scaledDiameter)
                ctx.stroke(
                    Path(borderPath),
                    with: .color(settings.borderColor.swiftUIColor),
                    lineWidth: settings.borderThickness
                )
            }
        }
        .frame(height: 136)
        .onContinuousHover { phase in
            switch phase {
            case .active(let loc): hoverPoint = loc
            case .ended: hoverPoint = nil
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.14), lineWidth: 1)
        )
    }
}

extension RGBAColor {
    var swiftUIColor: Color {
        Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }

    init(nsColor: NSColor) {
        let converted = nsColor.usingColorSpace(.sRGB) ?? nsColor
        self.init(
            red: Double(converted.redComponent),
            green: Double(converted.greenComponent),
            blue: Double(converted.blueComponent),
            alpha: Double(converted.alphaComponent)
        )
    }
}
