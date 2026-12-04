import CoreGraphics
import CursorDuckerCore
import XCTest

final class OverlayStateMachineTests: XCTestCase {
    func testAlwaysVisibleModeStaysVisiblePastIdleDelay() {
        var sm = OverlayStateMachine()
        let settings = HaloSettings(visibilityMode: .alwaysVisible, idleHideDelay: 1.0)

        sm.setHighlighterEnabled(
            true,
            now: 10.0,
            haloSettings: settings,
            currentDisplayID: 1,
            currentLocalPoint: CGPoint(x: 200, y: 300)
        )
        XCTAssertTrue(sm.snapshot.isHaloCurrentlyVisible)
        XCTAssertTrue(sm.snapshot.shouldRegisterResizeShortcuts)

        sm.tick(now: 15.0, haloSettings: settings)
        XCTAssertTrue(sm.snapshot.isHaloCurrentlyVisible)
    }

    func testWhileMovingModeHidesAfterIdleDelayAndReturnsOnMove() {
        var sm = OverlayStateMachine()
        let settings = HaloSettings(visibilityMode: .whileMoving, idleHideDelay: 1.0)

        sm.setHighlighterEnabled(
            true,
            now: 10.0,
            haloSettings: settings,
            currentDisplayID: 1,
            currentLocalPoint: CGPoint(x: 100, y: 100)
        )
        XCTAssertTrue(sm.snapshot.isHaloCurrentlyVisible)
        XCTAssertEqual(sm.nextIdleDeadline(haloSettings: settings), 11.0)

        // Before idle delay expires
        sm.tick(now: 10.8, haloSettings: settings)
        XCTAssertTrue(sm.snapshot.isHaloCurrentlyVisible)

        // After idle delay expires
        sm.tick(now: 11.1, haloSettings: settings)
        XCTAssertFalse(sm.snapshot.isHaloCurrentlyVisible)
        XCTAssertNil(sm.nextIdleDeadline(haloSettings: settings))

        // Pointer moves again -> returns immediately
        sm.handlePointerMove(
            displayID: 1,
            localPoint: CGPoint(x: 150, y: 120),
            now: 12.0,
            haloSettings: settings
        )
        XCTAssertTrue(sm.snapshot.isHaloCurrentlyVisible)
    }

    func testClicksOnlyModeIgnoresMovementAndAnchorsClickBursts() {
        var sm = OverlayStateMachine()
        let settings = HaloSettings(visibilityMode: .clicksOnly)

        sm.setHighlighterEnabled(
            true,
            now: 0,
            haloSettings: settings,
            currentDisplayID: 1,
            currentLocalPoint: CGPoint(x: 50, y: 50)
        )
        XCTAssertFalse(sm.snapshot.isHaloCurrentlyVisible)
        XCTAssertFalse(sm.shouldMonitorMouseMovement(haloSettings: settings))
        XCTAssertTrue(sm.shouldMonitorMouseClicks(haloSettings: settings))

        // Stationary primary click
        let clickPoint = CGPoint(x: 320, y: 240)
        sm.handleClick(
            kind: .primary,
            displayID: 1,
            localPoint: clickPoint,
            now: 1.0,
            haloSettings: settings,
            reducedMotion: false
        )
        XCTAssertEqual(sm.snapshot.activeClickBursts.count, 1)
        XCTAssertEqual(sm.snapshot.activeClickBursts[0].localPoint, clickPoint)
        XCTAssertEqual(sm.snapshot.activeClickBursts[0].kind, .primary)

        // Move pointer elsewhere -> click burst remains anchored at original clickPoint
        sm.handlePointerMove(displayID: 1, localPoint: CGPoint(x: 600, y: 400), now: 1.05, haloSettings: settings)
        XCTAssertFalse(sm.snapshot.isHaloCurrentlyVisible)
        XCTAssertEqual(sm.snapshot.activeClickBursts[0].localPoint, clickPoint)

        // Secondary click adds second burst
        sm.handleClick(
            kind: .secondary,
            displayID: 1,
            localPoint: CGPoint(x: 600, y: 400),
            now: 1.1,
            haloSettings: settings,
            reducedMotion: false
        )
        XCTAssertEqual(sm.snapshot.activeClickBursts.count, 2)
        XCTAssertEqual(sm.snapshot.activeClickBursts[1].kind, .secondary)

        // After duration expires, bursts clear and continuous refresh stops
        sm.tick(now: 2.0, haloSettings: settings)
        XCTAssertTrue(sm.snapshot.activeClickBursts.isEmpty)
        XCTAssertFalse(sm.needsContinuousRefresh(now: 2.0, haloSettings: settings))
    }

    func testDisabledStateStopsAllMonitoringRenderingAndResizeShortcuts() {
        var sm = OverlayStateMachine()
        let settings = HaloSettings(visibilityMode: .alwaysVisible)

        sm.setHighlighterEnabled(
            true,
            now: 0,
            haloSettings: settings,
            currentDisplayID: 1,
            currentLocalPoint: CGPoint(x: 10, y: 10)
        )
        sm.handleClick(
            kind: .primary,
            displayID: 1,
            localPoint: CGPoint(x: 10, y: 10),
            now: 0.1,
            haloSettings: settings,
            reducedMotion: false
        )
        XCTAssertTrue(sm.snapshot.shouldRegisterResizeShortcuts)

        // Turn off highlighter
        sm.setHighlighterEnabled(false, now: 0.2, haloSettings: settings, currentDisplayID: nil, currentLocalPoint: nil)
        XCTAssertFalse(sm.snapshot.isHaloCurrentlyVisible)
        XCTAssertTrue(sm.snapshot.activeClickBursts.isEmpty)
        XCTAssertFalse(sm.shouldMonitorMouseMovement(haloSettings: settings))
        XCTAssertFalse(sm.shouldMonitorMouseClicks(haloSettings: settings))
        XCTAssertFalse(sm.snapshot.shouldRegisterResizeShortcuts)
        XCTAssertFalse(sm.needsContinuousRefresh(now: 0.2, haloSettings: settings))
    }

    func testHoldCommandShiftGestureAnchorsAtStartAndExpandsWidthAndHeightIndependently() {
        var sm = OverlayStateMachine()
        let settings = HaloSettings(diameter: 48)
        let anchor = CGPoint(x: 400, y: 300)

        // When Highlighter is OFF, pressing ⌘+⇧ begins gesture without immediate flash (avoids ⌘⇧Z/⌘⇧4 flash)
        sm.beginHoldResizeGesture(displayID: 1, anchorLocalPoint: anchor, now: 1.0, haloSettings: settings)
        XCTAssertNotNil(sm.snapshot.holdResizeGesture)
        XCTAssertFalse(sm.snapshot.isHoldResizeVisible)

        // Dragging right 260pt and up 80pt expands width = 260 and height = 80 from anchor
        sm.updateHoldResizeGesture(cursorInAnchorDisplayLocalPoint: CGPoint(x: 660, y: 380), now: 1.02)
        XCTAssertTrue(sm.snapshot.isHoldResizeVisible)
        let rect1 = sm.snapshot.holdResizeGesture!.liveRect
        XCTAssertEqual(rect1.origin.x, 400, accuracy: 0.01)
        XCTAssertEqual(rect1.origin.y, 300, accuracy: 0.01)
        XCTAssertEqual(rect1.width, 260, accuracy: 0.01)
        XCTAssertEqual(rect1.height, 80, accuracy: 0.01)

        // Dragging horizontally across a single line (dy = 2pt) keeps clean 24pt minimum height
        sm.updateHoldResizeGesture(cursorInAnchorDisplayLocalPoint: CGPoint(x: 200, y: 302), now: 1.04)
        let rect2 = sm.snapshot.holdResizeGesture!.liveRect
        XCTAssertEqual(rect2.origin.x, 200, accuracy: 0.01)
        XCTAssertEqual(rect2.width, 200, accuracy: 0.01)
        XCTAssertEqual(rect2.height, 24, accuracy: 0.01)

        // Releasing ⌘+⇧ while Highlighter was OFF clears gesture cleanly
        sm.endHoldResizeGesture(
            currentDisplayID: 1,
            currentLocalPoint: CGPoint(x: 200, y: 302),
            now: 1.2,
            haloSettings: settings
        )
        XCTAssertNil(sm.snapshot.holdResizeGesture)
        XCTAssertFalse(sm.snapshot.isAnyOverlayEnabled)
    }

    func testHoldFnControlArrowGestureAnchorsTailAndDrawsToCursor() {
        var sm = OverlayStateMachine()
        let start = CGPoint(x: 500, y: 400)

        // Pressing Fn+Control begins arrow gesture without flashing until cursor drags >= 8pt
        sm.beginHoldArrowGesture(displayID: 1, startLocalPoint: start)
        XCTAssertNotNil(sm.snapshot.holdArrowGesture)
        XCTAssertFalse(sm.snapshot.isHoldArrowVisible)
        XCTAssertFalse(sm.snapshot.isAnyOverlayEnabled)
        XCTAssertTrue(sm.needsContinuousRefresh(now: 1.0, haloSettings: HaloSettings()))

        // Small jitter (< 8pt) keeps arrow hidden
        sm.updateHoldArrowGesture(cursorInAnchorDisplayLocalPoint: CGPoint(x: 504, y: 403))
        XCTAssertFalse(sm.snapshot.isHoldArrowVisible)

        // Dragging further shows the arrow pointing from start to cursor
        let end = CGPoint(x: 320, y: 210)
        sm.updateHoldArrowGesture(cursorInAnchorDisplayLocalPoint: end)
        XCTAssertTrue(sm.snapshot.isHoldArrowVisible)
        XCTAssertTrue(sm.snapshot.isAnyOverlayEnabled)
        XCTAssertEqual(sm.snapshot.holdArrowGesture?.startLocalPoint, start)
        XCTAssertEqual(sm.snapshot.holdArrowGesture?.endLocalPoint, end)

        // Releasing Fn+Control while Highlighter was OFF returns cleanly to idle
        sm.endHoldArrowGesture(currentDisplayID: 1, currentLocalPoint: end, now: 2.0)
        XCTAssertNil(sm.snapshot.holdArrowGesture)
        XCTAssertFalse(sm.snapshot.isAnyOverlayEnabled)
    }
}
