import AppKit
import CursorDucker
import CursorDuckerCore
import XCTest

@MainActor
final class OverlayIntegrationTests: XCTestCase {
    func testOverlayPanelIsClickThroughNonActivatingAndFullScreenCapable() {
        let panel = OverlayPanel(contentRect: CGRect(x: 0, y: 0, width: 800, height: 600))
        XCTAssertTrue(panel.ignoresMouseEvents)
        XCTAssertFalse(panel.canBecomeKey)
        XCTAssertFalse(panel.canBecomeMain)
        XCTAssertFalse(panel.isOpaque)
        XCTAssertEqual(panel.level, .screenSaver)
        XCTAssertTrue(panel.collectionBehavior.contains(.canJoinAllSpaces))
        XCTAssertTrue(panel.collectionBehavior.contains(.fullScreenAuxiliary))
        XCTAssertEqual(panel.sharingType, .readOnly)
        XCTAssertFalse(panel.hidesOnDeactivate)
    }

    func testHotKeyManagerDynamicallyRegistersAndReleasesResizeShortcuts() {
        let manager = HotKeyManager { _ in }
        defer { manager.unregisterAll() }

        // Use dedicated non-colliding bindings so we don't clash with AppDelegate's live defaults
        let shortcuts = ShortcutSettings(bindings: [
            .toggleHighlighter: HotKeyBinding(keyCode: 38, modifiers: [.control, .option, .shift, .command]), // ⌃⌥⇧⌘J
            .increaseSize: HotKeyBinding(keyCode: 40, modifiers: [.control, .option, .shift, .command]),      // ⌃⌥⇧⌘K
            .decreaseSize: HotKeyBinding(keyCode: 37, modifiers: [.control, .option, .shift, .command]),      // ⌃⌥⇧⌘L
            .increaseZoom: HotKeyBinding(keyCode: 35, modifiers: [.control, .option, .shift, .command]),      // ⌃⌥⇧⌘P
            .decreaseZoom: HotKeyBinding(keyCode: 31, modifiers: [.control, .option, .shift, .command]),      // ⌃⌥⇧⌘O
        ])

        // When highlighting is OFF, dynamic resize & zoom shortcuts must NOT be registered
        manager.syncBindings(from: shortcuts, enableResizeShortcuts: false, enableZoomShortcuts: false)
        XCTAssertEqual(manager.lastRegistrationStatus, noErr, "RegisterEventHotKey failed with status \(manager.lastRegistrationStatus)")
        XCTAssertTrue(manager.registeredActions.contains(.toggleHighlighter))
        XCTAssertFalse(manager.registeredActions.contains(.increaseSize))
        XCTAssertFalse(manager.registeredActions.contains(.decreaseSize))
        XCTAssertFalse(manager.registeredActions.contains(.increaseZoom))
        XCTAssertFalse(manager.registeredActions.contains(.decreaseZoom))

        // When highlighting is ON, resize shortcuts become registered
        manager.syncBindings(from: shortcuts, enableResizeShortcuts: true, enableZoomShortcuts: false)
        XCTAssertEqual(manager.lastRegistrationStatus, noErr)
        XCTAssertTrue(manager.registeredActions.contains(.increaseSize))
        XCTAssertTrue(manager.registeredActions.contains(.decreaseSize))
        XCTAssertFalse(manager.registeredActions.contains(.increaseZoom))

        // When highlighting turns OFF again, resize shortcuts are released
        manager.syncBindings(from: shortcuts, enableResizeShortcuts: false, enableZoomShortcuts: false)
        XCTAssertFalse(manager.registeredActions.contains(.increaseSize))
        XCTAssertFalse(manager.registeredActions.contains(.decreaseSize))
    }

    func testControllerStopsMonitoringAndRenderingWhenDisabled() {
        let suiteName = "com.cursorducker.apptests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = SettingsStore(userDefaults: defaults)
        let controller = AppController(settingsStore: store)

        XCTAssertFalse(controller.isHighlighterEnabled)
        XCTAssertFalse(controller.pointerMonitor.isMonitoring)
        XCTAssertFalse(controller.refreshDriver.isRunning)

        controller.setHighlighterEnabled(true)
        XCTAssertTrue(controller.isHighlighterEnabled)
        XCTAssertTrue(controller.pointerMonitor.isMonitoring)

        controller.setHighlighterEnabled(false)
        XCTAssertFalse(controller.isHighlighterEnabled)
        XCTAssertFalse(controller.pointerMonitor.isMonitoring)
        XCTAssertFalse(controller.refreshDriver.isRunning)
    }

    func testDisplayCoordinatorReconcilesEmptyDisplayListCleanly() {
        let coordinator = DisplayOverlayCoordinator()
        coordinator.reconcileDisplays(using: [])
        XCTAssertTrue(coordinator.allSlots.isEmpty)
        // Restore live displays
        coordinator.reconcileDisplays()
    }

    func testSpotlightAndHighlighterNeverRequestScreenRecordingPermission() {
        let suiteName = "com.cursorducker.apptests.perm.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = SettingsStore(userDefaults: defaults)
        let controller = AppController(settingsStore: store)
        let spotlight = SpotlightController(coordinator: controller.overlayCoordinator)
        let permissions = PermissionManager()

        controller.onRenderMotionLayers = { snapshot, settings in
            spotlight.render(snapshot: snapshot, settings: settings.spotlight)
        }

        controller.setHighlighterEnabled(true)
        controller.setSpotlightEnabled(true)
        XCTAssertTrue(controller.isHighlighterEnabled)
        XCTAssertTrue(controller.isSpotlightEnabled)
        XCTAssertFalse(permissions.didRequestPermissionInSession)

        controller.disableAllOverlays()
        XCTAssertFalse(controller.isHighlighterEnabled)
        XCTAssertFalse(controller.isSpotlightEnabled)
        XCTAssertFalse(controller.pointerMonitor.isMonitoring)
    }

    func testAnnotationSessionManagesActiveDisplayAndResetsMouseInterceptionOnExit() {
        let suiteName = "com.cursorducker.apptests.annot.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = SettingsStore(userDefaults: defaults)
        let controller = AppController(settingsStore: store)
        let capture = ScreenCaptureService()
        let permissions = PermissionManager()
        let exporter = ScreenshotExporter(captureService: capture, permissionManager: permissions)
        let session = AnnotationSessionController(
            appController: controller,
            coordinator: controller.overlayCoordinator,
            exporter: exporter
        )

        guard let firstSlot = controller.overlayCoordinator.allSlots.first else {
            return // Headless environment with zero screens
        }

        session.setAnnotationEnabled(true, preferredDisplayID: firstSlot.displayID)
        XCTAssertNotNil(session.activeCanvas)
        XCTAssertFalse(permissions.didRequestPermissionInSession)

        session.setAnnotationEnabled(false, preferredDisplayID: firstSlot.displayID)
        XCTAssertNil(session.activeCanvas)
        XCTAssertTrue(firstSlot.panel.ignoresMouseEvents)
        XCTAssertFalse(firstSlot.panel.allowsKeyFocusForTextAnnotation)
    }

    func testModifierGestureMonitorMatchesOnlyPureCommandShift() {
        XCTAssertTrue(ModifierGestureMonitor.isPureCommandShift([.command, .shift]))
        XCTAssertFalse(ModifierGestureMonitor.isPureCommandShift([.command]))
        XCTAssertFalse(ModifierGestureMonitor.isPureCommandShift([.shift]))
        XCTAssertFalse(ModifierGestureMonitor.isPureCommandShift([.command, .shift, .option]))
        XCTAssertFalse(ModifierGestureMonitor.isPureCommandShift([.command, .shift, .control]))
    }

    func testModifierGestureMonitorMatchesOnlyPureFnControl() {
        XCTAssertTrue(ModifierGestureMonitor.isPureFnControl([.function, .control]))
        XCTAssertFalse(ModifierGestureMonitor.isPureFnControl([.function]))
        XCTAssertFalse(ModifierGestureMonitor.isPureFnControl([.control]))
        XCTAssertFalse(ModifierGestureMonitor.isPureFnControl([.function, .control, .command]))
        XCTAssertFalse(ModifierGestureMonitor.isPureFnControl([.function, .control, .option]))
        XCTAssertFalse(ModifierGestureMonitor.isPureFnControl([.function, .control, .shift]))
    }

    func testAnnotationKeyboardShortcutsDoNotBindDAndSwitchTrackpadModeWithM() throws {
        let canvas = AnnotationCanvasView(frame: CGRect(x: 0, y: 0, width: 1200, height: 800))
        canvas.isAnnotationActive = true
        var current = AnnotationSettings(touchDrawEnabled: false, trackpadDrawMode: .cursorGlide)
        canvas.settings = current
        canvas.onSettingsUpdate = { transform in
            transform(&current)
            canvas.settings = current
        }

        // 'D' must NOT toggle touchDrawEnabled (manual setting only)
        let dEvent = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: "d",
            charactersIgnoringModifiers: "d",
            isARepeat: false,
            keyCode: 2
        ))
        XCTAssertFalse(canvas.handleAnnotationKeyDown(dEvent))
        XCTAssertFalse(current.touchDrawEnabled)

        let mEvent = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: "m",
            charactersIgnoringModifiers: "m",
            isARepeat: false,
            keyCode: 46
        ))
        XCTAssertTrue(canvas.handleAnnotationKeyDown(mEvent))
        XCTAssertEqual(current.trackpadDrawMode, .tabletSurface)
        XCTAssertTrue(canvas.handleAnnotationKeyDown(mEvent))
        XCTAssertEqual(current.trackpadDrawMode, .cursorGlide)
    }

    func testEnablingWhiteboardDirectlyStartsAnnotationSessionAndWhiteboardCanvas() {
        let suiteName = "com.cursorducker.apptests.wb.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = SettingsStore(userDefaults: defaults)
        let controller = AppController(settingsStore: store)
        let capture = ScreenCaptureService()
        let permissions = PermissionManager()
        let exporter = ScreenshotExporter(captureService: capture, permissionManager: permissions)
        let session = AnnotationSessionController(
            appController: controller,
            coordinator: controller.overlayCoordinator,
            exporter: exporter
        )

        controller.onToggleAnnotationHook = { [weak controller] enabled in
            session.setAnnotationEnabled(enabled, preferredDisplayID: controller?.snapshot.activeDisplayID)
        }
        controller.onToggleWhiteboardHook = { [weak controller] _ in
            guard let controller else { return }
            session.syncSettings(controller.settings, snapshot: controller.snapshot)
        }
        controller.onSyncSettingsOrToggle = { snapshot, settings in
            session.syncSettings(settings, snapshot: snapshot)
        }

        guard !controller.overlayCoordinator.allSlots.isEmpty else { return }

        // Enable Whiteboard directly while Annotation is OFF
        controller.setWhiteboardEnabled(true)
        XCTAssertTrue(controller.isWhiteboardEnabled)
        XCTAssertTrue(controller.isAnnotationEnabled)
        XCTAssertNotNil(session.activeCanvas)
        XCTAssertEqual(session.activeCanvas?.isAnnotationActive, true)
        XCTAssertEqual(session.activeCanvas?.isWhiteboardEnabled, true)

        controller.disableAllOverlays()
        XCTAssertFalse(controller.isWhiteboardEnabled)
        XCTAssertFalse(controller.isAnnotationEnabled)
        XCTAssertNil(session.activeCanvas)
    }

    func testFunPointerRendererProducesRetinaSpritesForAllStyles() {
        XCTAssertNil(FunPointerRenderer.makeSprite(
            style: .none,
            scaleFactor: 1.0,
            showStick: true,
            accentColor: .amber,
            customEmoji: "🦆",
            backingScale: 2.0
        ))

        for style in FunPointerStyle.allCases where style != .none {
            let sprite = FunPointerRenderer.makeSprite(
                style: style,
                scaleFactor: 1.0,
                showStick: true,
                accentColor: .amber,
                customEmoji: "🦆",
                backingScale: 2.0
            )
            XCTAssertNotNil(sprite, "Expected sprite for \(style)")
            XCTAssertGreaterThan(sprite?.image.width ?? 0, 100)
            XCTAssertGreaterThan(sprite?.image.height ?? 0, 100)
            XCTAssertGreaterThan(sprite?.hotspotAnchorPoint.x ?? 0, 0)
            XCTAssertLessThan(sprite?.hotspotAnchorPoint.x ?? 1, 1)
            XCTAssertGreaterThan(sprite?.hotspotAnchorPoint.y ?? 0, 0)
            XCTAssertLessThan(sprite?.hotspotAnchorPoint.y ?? 1, 1)
        }
    }
}
