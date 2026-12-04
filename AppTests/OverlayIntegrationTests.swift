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
}
