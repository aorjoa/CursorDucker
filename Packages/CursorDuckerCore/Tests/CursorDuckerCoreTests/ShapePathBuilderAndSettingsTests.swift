import CoreGraphics
import CursorDuckerCore
import XCTest

final class ShapePathBuilderAndSettingsTests: XCTestCase {
    func testAllHaloShapesCenterExactlyOnHotspot() {
        let hotspot = CGPoint(x: 312.5, y: 488.25)
        let diameter: CGFloat = 48

        for shape in HaloShape.allCases {
            let path = ShapePathBuilder.path(for: shape, center: hotspot, diameter: diameter)
            let box = path.boundingBoxOfPath
            XCTAssertEqual(box.midX, hotspot.x, accuracy: 0.01, "Failed midX for \(shape)")
            XCTAssertEqual(box.midY, hotspot.y, accuracy: 0.01, "Failed midY for \(shape)")
            XCTAssertEqual(box.width, diameter, accuracy: 0.01, "Failed width for \(shape)")
            XCTAssertEqual(box.height, diameter, accuracy: 0.01, "Failed height for \(shape)")
        }
    }

    func testPrimaryAndSecondaryClicksAreDistinctWithoutColorInStandardAndReducedMotion() {
        for reducedMotion in [false, true] {
            let primary = ShapePathBuilder.clickRings(
                kind: .primary,
                baseDiameter: 48,
                outlineThickness: 3,
                progress: 0.4,
                reducedMotion: reducedMotion
            )
            let secondary = ShapePathBuilder.clickRings(
                kind: .secondary,
                baseDiameter: 48,
                outlineThickness: 3,
                progress: 0.4,
                reducedMotion: reducedMotion
            )
            XCTAssertEqual(primary.count, 1)
            XCTAssertEqual(secondary.count, 2)
            XCTAssertNotEqual(secondary[0].diameter, secondary[1].diameter)
            XCTAssertFalse(secondary[1].dashPattern.isEmpty)
        }

        // Reduced motion keeps diameters stationary across animation progress
        let rmStart = ShapePathBuilder.clickRings(kind: .primary, baseDiameter: 48, outlineThickness: 3, progress: 0.1, reducedMotion: true)
        let rmEnd = ShapePathBuilder.clickRings(kind: .primary, baseDiameter: 48, outlineThickness: 3, progress: 0.8, reducedMotion: true)
        XCTAssertEqual(rmStart[0].diameter, rmEnd[0].diameter, accuracy: 0.001)
    }

    func testSettingsPersistenceRoundTripAndReset() {
        let suiteName = "com.cursorducker.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = SettingsStore(userDefaults: defaults)
        XCTAssertEqual(store.load().halo.diameter, 48)
        XCTAssertEqual(store.load().halo.outlineThickness, 3)
        XCTAssertEqual(store.load().halo.idleHideDelay, 1.0)

        store.update { settings in
            settings.halo.shape = .diamond
            settings.halo.diameter = 72
            settings.halo.visibilityMode = .whileMoving
            settings.halo.idleHideDelay = 2.5
        }

        // Simulate relaunch with new SettingsStore reading same UserDefaults
        let reloadedStore = SettingsStore(userDefaults: defaults)
        let reloaded = reloadedStore.load()
        XCTAssertEqual(reloaded.halo.shape, .diamond)
        XCTAssertEqual(reloaded.halo.diameter, 72)
        XCTAssertEqual(reloaded.halo.visibilityMode, .whileMoving)
        XCTAssertEqual(reloaded.halo.idleHideDelay, 2.5)

        // Reset to defaults
        let reset = reloadedStore.resetToDefaults()
        XCTAssertEqual(reset, .default)
        XCTAssertEqual(reloadedStore.load(), .default)
    }

    func testCuratedPresetsAndClickSqueezeScale() {
        XCTAssertGreaterThanOrEqual(HaloPreset.curated.count, 5)
        var halo = HaloSettings()
        let neon = HaloPreset.curated.first { $0.id == "neon-prism" }!
        neon.apply(to: &halo)
        XCTAssertEqual(halo.visualStyle, .gradientRing)
        XCTAssertEqual(halo.color, neon.color)
        XCTAssertEqual(halo.gradientEndColor, neon.gradientEndColor)

        // Tactile click dip occurs briefly when motion is enabled, and stays 1.0 in Reduced Motion
        let dip = ShapePathBuilder.clickSqueezeScale(sinceClickElapsed: 0.06, reducedMotion: false)
        XCTAssertLessThan(dip, 0.95)
        let settled = ShapePathBuilder.clickSqueezeScale(sinceClickElapsed: 0.3, reducedMotion: false)
        XCTAssertEqual(settled, 1.0, accuracy: 0.001)
        let reduced = ShapePathBuilder.clickSqueezeScale(sinceClickElapsed: 0.06, reducedMotion: true)
        XCTAssertEqual(reduced, 1.0, accuracy: 0.001)

        // Fun pointer click-nod rotates briefly on click and stays 0 in Reduced Motion
        let nod = ShapePathBuilder.clickNodAngleRadians(sinceClickElapsed: 0.07, reducedMotion: false)
        XCTAssertGreaterThan(nod, 0.1)
        XCTAssertEqual(ShapePathBuilder.clickNodAngleRadians(sinceClickElapsed: 0.07, reducedMotion: true), 0, accuracy: 0.0001)

        // FunPointerStyle round-trip & scale clamping
        let funHalo = HaloSettings(funPointer: .rubberDuck, funPointerScale: 5.0, showPointerStick: true, customPointerEmoji: "🦆")
        XCTAssertEqual(funHalo.funPointer, .rubberDuck)
        XCTAssertEqual(funHalo.funPointerScale, HaloSettings.maxFunPointerScale, accuracy: 0.001)
    }

    func testTaperedArrowPathsGeometryAndThreshold() {
        // Too short (< 8pt) returns nil
        XCTAssertNil(ShapePathBuilder.taperedArrowPaths(
            from: CGPoint(x: 100, y: 100),
            to: CGPoint(x: 105, y: 103)
        ))

        let start = CGPoint(x: 420, y: 380)
        let end = CGPoint(x: 240, y: 180)
        let arrow = ShapePathBuilder.taperedArrowPaths(from: start, to: end)
        XCTAssertNotNil(arrow)
        if let arrow {
            let shaftBox = arrow.shaft.boundingBoxOfPath
            let headBox = arrow.head.boundingBoxOfPath
            XCTAssertFalse(shaftBox.isEmpty)
            XCTAssertFalse(headBox.isEmpty)
            XCTAssertLessThanOrEqual(shaftBox.minX, end.x + 0.5)
            XCTAssertGreaterThanOrEqual(shaftBox.maxX, start.x - 0.5)
            XCTAssertLessThanOrEqual(headBox.minY, end.y + 0.5)
        }
    }

    func testShortcutConflictDetection() {
        var shortcuts = ShortcutSettings()
        XCTAssertTrue(shortcuts.detectConflicts().isEmpty)

        // Assign same shortcut to two actions
        let shared = HotKeyBinding(keyCode: 4, modifiers: [.control, .option])
        shortcuts.setBinding(shared, for: .toggleHighlighter)
        shortcuts.setBinding(shared, for: .toggleSpotlight)

        let conflicts = shortcuts.detectConflicts()
        XCTAssertEqual(conflicts.count, 1)
        XCTAssertEqual(Set(conflicts[0].actions), Set([.toggleHighlighter, .toggleSpotlight]))
    }
}
