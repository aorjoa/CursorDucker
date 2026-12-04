import AppKit
@testable import CursorDucker
import CursorDuckerCore
import SwiftUI
import XCTest

@MainActor
final class ReadmeScreenshotGeneratorTests: XCTestCase {
    func testGenerateReadmeScreenshotsWhenRequested() throws {
        guard ProcessInfo.processInfo.environment["GENERATE_README_IMAGES"] == "1" else {
            return
        }

        let outDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CursorDuckerReadmeImages", isDirectory: true)
        try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

        let suiteName = "com.cursorducker.readme.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = SettingsStore(userDefaults: defaults)
        let controller = AppController(settingsStore: store)
        controller.setHighlighterEnabled(true)
        defer {
            controller.disableAllOverlays()
            controller.hotKeyManager.unregisterAll()
            controller.pointerMonitor.stop()
            controller.modifierGestureMonitor.setEnabled(false)
            controller.refreshDriver.stop()
        }

        // 1. Hero Showcase (rendered with real ShapePathBuilder & AnnotationRenderer geometry)
        let heroView = ReadmeHeroShowcaseView()
        try capture(
            view: heroView,
            size: CGSize(width: 960, height: 540),
            appearance: .darkAqua,
            to: outDir.appendingPathComponent("hero-showcase.png")
        )

        // 2. Menu Bar Popover (framed on subtle translucent studio backdrop)
        let popoverCard = ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.10, green: 0.12, blue: 0.18),
                    Color(red: 0.16, green: 0.14, blue: 0.24)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            MenuBarPopoverView(controller: controller)
                .background(Color(nsColor: .windowBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.45), radius: 22, y: 12)
                .padding(32)
        }
        try capture(
            view: popoverCard,
            size: CGSize(width: 420, height: 572),
            appearance: .darkAqua,
            to: outDir.appendingPathComponent("menubar-popover.png")
        )

        // 3. Settings — Pointer Tab
        let pointerNav = SettingsNavigationState(selectedTab: .pointer)
        try capture(
            view: framedSettingsWindow(SettingsView(controller: controller, navState: pointerNav)),
            size: CGSize(width: 844, height: 684),
            appearance: .darkAqua,
            to: outDir.appendingPathComponent("settings-pointer.png")
        )

        // 4. Settings — Spotlight Tab
        let spotlightNav = SettingsNavigationState(selectedTab: .spotlight)
        try capture(
            view: framedSettingsWindow(SettingsView(controller: controller, navState: spotlightNav)),
            size: CGSize(width: 844, height: 684),
            appearance: .darkAqua,
            to: outDir.appendingPathComponent("settings-spotlight.png")
        )

        // 5. Settings — Shortcuts Tab
        let shortcutsNav = SettingsNavigationState(selectedTab: .shortcuts)
        try capture(
            view: framedSettingsWindow(SettingsView(controller: controller, navState: shortcutsNav)),
            size: CGSize(width: 844, height: 684),
            appearance: .darkAqua,
            to: outDir.appendingPathComponent("settings-shortcuts.png")
        )

        // 6. Fun Pointer Showcase Sheet (all illustrated pointers at 2x Retina)
        try capture(
            view: FunPointerContactSheetView(),
            size: CGSize(width: 960, height: 420),
            appearance: .darkAqua,
            to: outDir.appendingPathComponent("fun-pointers.png")
        )

        print("README_IMAGES_DIR=\(outDir.path)")
    }

    private func framedSettingsWindow<Content: View>(_ content: Content) -> some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.08, green: 0.10, blue: 0.15),
                    Color(red: 0.14, green: 0.12, blue: 0.20)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            content
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.5), radius: 24, y: 12)
                .padding(32)
        }
    }

    private func capture<V: View>(
        view: V,
        size: CGSize,
        appearance name: NSAppearance.Name,
        to url: URL
    ) throws {
        let appearance = NSAppearance(named: name)
        let window = NSWindow(
            contentRect: CGRect(origin: CGPoint(x: -5000, y: -5000), size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = appearance
        window.isOpaque = true
        window.backgroundColor = .clear

        let hosting = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        hosting.appearance = appearance
        hosting.frame = CGRect(origin: .zero, size: size)
        window.contentView = hosting

        window.layoutIfNeeded()
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.08))
        hosting.layoutSubtreeIfNeeded()

        let scale: CGFloat = 2.0
        let pixelW = Int(size.width * scale)
        let pixelH = Int(size.height * scale)

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelW,
            pixelsHigh: pixelH,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            XCTFail("Could not allocate bitmap")
            return
        }
        rep.size = size

        hosting.cacheDisplay(in: hosting.bounds, to: rep)

        guard let pngData = rep.representation(using: .png, properties: [:]) else {
            XCTFail("Could not encode PNG for \(url.lastPathComponent)")
            return
        }
        try pngData.write(to: url)
        window.orderOut(nil)
    }
}

/// Renders a crisp visual showcase of CursorDucker's live presentation features using the real
/// `ShapePathBuilder` geometry: Studio Amber halo + click ripples, `⌘⇧` width×height region highlight,
/// and vector annotation callouts over a realistic macOS code/slide scene.
private struct ReadmeHeroShowcaseView: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.06, green: 0.07, blue: 0.11),
                    Color(red: 0.10, green: 0.11, blue: 0.17),
                    Color(red: 0.07, green: 0.09, blue: 0.14)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Mock macOS IDE / Presentation window
            VStack(spacing: 0) {
                // Window titlebar
                HStack(spacing: 8) {
                    Circle().fill(Color(red: 1.0, green: 0.37, blue: 0.34)).frame(width: 11, height: 11)
                    Circle().fill(Color(red: 1.0, green: 0.74, blue: 0.18)).frame(width: 11, height: 11)
                    Circle().fill(Color(red: 0.15, green: 0.79, blue: 0.25)).frame(width: 11, height: 11)
                    Spacer()
                    Text("PresentationController.swift — CursorDucker Demo")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.white.opacity(0.65))
                    Spacer()
                    HStack(spacing: 5) {
                        Circle().fill(Color.orange).frame(width: 7, height: 7)
                        Text("120 Hz Overlay")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(.white.opacity(0.75))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.white.opacity(0.08))
                    .clipShape(Capsule())
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background(Color.white.opacity(0.05))

                Divider().background(Color.white.opacity(0.1))

                // Split stage: Code editor on left, Keynote metric slide on right
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 11) {
                        codeLine(num: "01", text: "import AppKit", color: Color(red: 0.96, green: 0.44, blue: 0.64))
                        codeLine(num: "02", text: "import CursorDuckerCore", color: Color(red: 0.96, green: 0.44, blue: 0.64))
                        codeLine(num: "03", text: "", color: .clear)
                        codeLine(num: "04", text: "@MainActor final class OverlayPanel: NSPanel {", color: .white.opacity(0.92))
                        codeLine(num: "05", text: "    ignoresMouseEvents = true", color: Color(red: 0.48, green: 0.86, blue: 0.98))
                        codeLine(num: "06", text: "    level = .screenSaver", color: Color(red: 0.48, green: 0.86, blue: 0.98))
                        codeLine(num: "07", text: "    collectionBehavior = [.canJoinAllSpaces, .stationary]", color: Color(red: 0.99, green: 0.82, blue: 0.46))
                        codeLine(num: "08", text: "    sharingType = .readOnly", color: Color(red: 0.56, green: 0.92, blue: 0.62))
                        codeLine(num: "09", text: "}", color: .white.opacity(0.92))
                        Spacer()
                    }
                    .padding(22)
                    .frame(width: 540, alignment: .leading)

                    Divider().background(Color.white.opacity(0.08))

                    // Right slide card
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Q4 LIVE DEMO")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundColor(Color(red: 1.0, green: 0.72, blue: 0.14))
                            .tracking(1.2)
                        Text("Zero-Permission\nmacOS Presenter")
                            .font(.system(size: 23, weight: .bold))
                            .foregroundColor(.white)

                        VStack(spacing: 9) {
                            metricPill(label: "Tracking Latency", value: "< 1 Frame @ 120 Hz", accent: .green)
                            metricPill(label: "Idle Render CPU", value: "0.0%", accent: .cyan)
                            metricPill(label: "App Sandbox", value: "Verified", accent: .orange)
                        }

                        Spacer()
                    }
                    .padding(22)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.025))
                }
            }
            .frame(width: 860, height: 420)
            .background(Color(red: 0.11, green: 0.12, blue: 0.17))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.55), radius: 30, y: 16)

            // Real ShapePathBuilder overlay demonstrations
            Canvas { ctx, _ in
                // 1. ⌘+⇧ Width × Height expanded region highlight around line 07
                let regionRect = CGRect(x: 96, y: 270, width: 472, height: 29)
                let regionPath = Path(ShapePathBuilder.path(for: .roundedSquare, in: regionRect))
                ctx.fill(regionPath, with: .color(Color(red: 1.0, green: 0.72, blue: 0.14).opacity(0.12)))
                ctx.drawLayer { layerCtx in
                    layerCtx.addFilter(.shadow(color: Color(red: 1.0, green: 0.72, blue: 0.14).opacity(0.75), radius: 10))
                    layerCtx.stroke(
                        regionPath,
                        with: .color(Color(red: 1.0, green: 0.72, blue: 0.14)),
                        style: StrokeStyle(lineWidth: 2.8, lineCap: .round, lineJoin: .round)
                    )
                }

                // 2. Studio Neon Prism Pointer Halo + Primary Click Ripple on the right slide
                let haloCenter = CGPoint(x: 740, y: 274)
                let clickRings = ShapePathBuilder.clickRings(
                    kind: .secondary,
                    baseDiameter: 56,
                    outlineThickness: 3,
                    progress: 0.35,
                    reducedMotion: false
                )
                for ring in clickRings {
                    let ringPath = Path(ShapePathBuilder.path(for: .circle, center: haloCenter, diameter: ring.diameter))
                    ctx.stroke(
                        ringPath,
                        with: .color(Color(red: 0.16, green: 0.62, blue: 0.98).opacity(ring.opacity)),
                        style: StrokeStyle(lineWidth: ring.lineWidth, lineCap: .round, dash: ring.dashPattern)
                    )
                }

                let haloPath = Path(ShapePathBuilder.path(for: .circle, center: haloCenter, diameter: 54))
                ctx.fill(haloPath, with: .color(Color(red: 1.0, green: 0.34, blue: 0.56).opacity(0.10)))
                ctx.drawLayer { layerCtx in
                    layerCtx.addFilter(.shadow(color: Color(red: 1.0, green: 0.34, blue: 0.56).opacity(0.8), radius: 10))
                    layerCtx.stroke(
                        haloPath,
                        with: .linearGradient(
                            Gradient(colors: [
                                Color(red: 1.0, green: 0.34, blue: 0.56),
                                Color(red: 0.42, green: 0.44, blue: 1.0)
                            ]),
                            startPoint: CGPoint(x: haloCenter.x - 27, y: haloCenter.y - 27),
                            endPoint: CGPoint(x: haloCenter.x + 27, y: haloCenter.y + 27)
                        ),
                        style: StrokeStyle(lineWidth: 3.5)
                    )
                }

                // Subtle annotation callout arrow pointing to ⌘+⇧ region
                var arrow = Path()
                arrow.move(to: CGPoint(x: 280, y: 374))
                arrow.addLine(to: CGPoint(x: 326, y: 308))
                ctx.stroke(arrow, with: .color(Color(red: 0.98, green: 0.36, blue: 0.28)), style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
                var head = Path()
                head.move(to: CGPoint(x: 312, y: 312))
                head.addLine(to: CGPoint(x: 326, y: 308))
                head.addLine(to: CGPoint(x: 326, y: 322))
                ctx.stroke(head, with: .color(Color(red: 0.98, green: 0.36, blue: 0.28)), style: StrokeStyle(lineWidth: 3.2, lineCap: .round, lineJoin: .round))
            }

            // Clean callout labels
            VStack {
                Spacer()
                HStack(spacing: 16) {
                    calloutBadge(icon: "arrow.up.left.and.arrow.down.right", text: "Hold ⌘⇧ + Drag to Expand Width × Height", tint: Color(red: 1.0, green: 0.72, blue: 0.14))
                    calloutBadge(icon: "cursorarrow.click.2", text: "Gradient Halo + 1-Ring / 2-Ring Click Feedback", tint: Color(red: 1.0, green: 0.34, blue: 0.56))
                }
                .padding(.bottom, 16)
            }
        }
    }

    private func codeLine(num: String, text: String, color: Color) -> some View {
        HStack(spacing: 14) {
            Text(num)
                .font(.system(size: 12, design: .monospaced))
                .foregroundColor(.white.opacity(0.28))
            Text(text)
                .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                .foregroundColor(color)
                .lineLimit(1)
        }
    }

    private func metricPill(label: String, value: String, accent: Color) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11.5))
                .foregroundColor(.white.opacity(0.65))
            Spacer()
            Text(value)
                .font(.system(size: 11.5, weight: .bold))
                .foregroundColor(accent)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func calloutBadge(icon: String, text: String, tint: Color) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(tint)
            Text(text)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(.white.opacity(0.92))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color.black.opacity(0.55))
        .clipShape(Capsule())
        .overlay(Capsule().strokeBorder(tint.opacity(0.45), lineWidth: 1))
    }
}

private struct FunPointerContactSheetView: View {
    private let styles: [FunPointerStyle] = [.handStick, .rubberDuck, .magicWand, .catPaw, .laserWand, .rocket]

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.08, green: 0.09, blue: 0.14),
                    Color(red: 0.13, green: 0.14, blue: 0.21)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(spacing: 16) {
                Text("Fun Pointer Mode — 120 Hz Retina Pointers")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.white.opacity(0.92))

                HStack(spacing: 14) {
                    ForEach(styles) { style in
                        VStack(spacing: 10) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(Color.white.opacity(0.06))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                                    )
                                if let sprite = FunPointerRenderer.makeSprite(
                                    style: style,
                                    scaleFactor: 0.85,
                                    showStick: true,
                                    accentColor: .coral,
                                    customEmoji: "🦆",
                                    backingScale: 2.0
                                ) {
                                    Image(nsImage: NSImage(cgImage: sprite.image, size: sprite.logicalSize))
                                        .resizable()
                                        .aspectRatio(contentMode: .fit)
                                        .padding(10)
                                }
                            }
                            .frame(width: 138, height: 240)

                            Text(style.displayName)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.white.opacity(0.88))
                        }
                    }
                }
            }
            .padding(24)
        }
    }
}
