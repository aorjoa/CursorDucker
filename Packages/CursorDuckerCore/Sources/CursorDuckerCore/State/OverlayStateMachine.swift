import CoreGraphics
import Foundation

public struct ClickBurst: Equatable, Identifiable, Sendable {
    public let id: UUID
    public let displayID: UInt32
    /// Anchored point in display-local coordinates; never moves after click down.
    public let localPoint: CGPoint
    public let kind: ClickKind
    public let startTime: TimeInterval
    public let duration: TimeInterval

    public init(
        id: UUID = UUID(),
        displayID: UInt32,
        localPoint: CGPoint,
        kind: ClickKind,
        startTime: TimeInterval,
        duration: TimeInterval = 0.36
    ) {
        self.id = id
        self.displayID = displayID
        self.localPoint = localPoint
        self.kind = kind
        self.startTime = startTime
        self.duration = duration
    }

    public func progress(at now: TimeInterval) -> Double {
        guard duration > 0 else { return 1.0 }
        return min(max((now - startTime) / duration, 0.0), 1.0)
    }

    public func isExpired(at now: TimeInterval) -> Bool {
        (now - startTime) >= duration
    }
}

public struct HoldResizeGestureState: Equatable, Sendable {
    public let displayID: UInt32
    /// Beginning cursor location in display-local coordinates where ⌘+⇧ was pressed.
    public let anchorLocalPoint: CGPoint
    /// Current live bounding rectangle expanding independently in width and height from `anchorLocalPoint` to cursor.
    public var liveRect: CGRect
    /// True once the gesture has crossed the activation threshold (moved ≥ 4pt or held ≥ 120ms).
    public var isVisible: Bool
    /// True once the user actually dragged the cursor to expand width/height.
    public var didDragResize: Bool
    public let startedAt: TimeInterval

    public init(
        displayID: UInt32,
        anchorLocalPoint: CGPoint,
        liveRect: CGRect,
        isVisible: Bool = false,
        didDragResize: Bool = false,
        startedAt: TimeInterval
    ) {
        self.displayID = displayID
        self.anchorLocalPoint = anchorLocalPoint
        self.liveRect = liveRect
        self.isVisible = isVisible
        self.didDragResize = didDragResize
        self.startedAt = startedAt
    }

    /// Computes a continuous bounding rectangle from `anchor` to `cursor` with independent width
    /// and height. Enforces `minimumExtent` smoothly on each axis so dragging horizontally across
    /// a single line of text stays cleanly visible instead of collapsing to 0 height.
    public static func rectForDrag(
        from anchor: CGPoint,
        to cursor: CGPoint,
        minimumExtent: CGFloat = 24,
        maximumExtent: CGFloat = 2400
    ) -> CGRect {
        let minSize = max(minimumExtent, HaloSettings.minDiameter)
        let dx = cursor.x - anchor.x
        let dy = cursor.y - anchor.y

        let x: CGFloat
        let width: CGFloat
        if abs(dx) >= minSize {
            let clampedW = min(abs(dx), maximumExtent)
            width = clampedW
            x = dx >= 0 ? anchor.x : (anchor.x - clampedW)
        } else {
            width = minSize
            x = (anchor.x + cursor.x) / 2.0 - minSize / 2.0
        }

        let y: CGFloat
        let height: CGFloat
        if abs(dy) >= minSize {
            let clampedH = min(abs(dy), maximumExtent)
            height = clampedH
            y = dy >= 0 ? anchor.y : (anchor.y - clampedH)
        } else {
            height = minSize
            y = (anchor.y + cursor.y) / 2.0 - minSize / 2.0
        }

        return CGRect(x: x, y: y, width: width, height: height)
    }
}

public struct HoldArrowGestureState: Equatable, Sendable {
    public let displayID: UInt32
    /// Tail origin in display-local coordinates where Fn+Control was pressed.
    public let startLocalPoint: CGPoint
    /// Live arrowhead tip following the cursor in display-local coordinates.
    public var endLocalPoint: CGPoint
    /// True once cursor has dragged far enough (`>= 8 pt`) to form a visible arrow.
    public var isVisible: Bool

    public init(
        displayID: UInt32,
        startLocalPoint: CGPoint,
        endLocalPoint: CGPoint,
        isVisible: Bool = false
    ) {
        self.displayID = displayID
        self.startLocalPoint = startLocalPoint
        self.endLocalPoint = endLocalPoint
        self.isVisible = isVisible
    }
}

public struct OverlayStateSnapshot: Equatable, Sendable {
    public var isHighlighterEnabled: Bool
    public var isSpotlightEnabled: Bool
    public var isMagnificationEnabled: Bool
    public var isAnnotationEnabled: Bool
    public var isWhiteboardEnabled: Bool
    public var isHaloCurrentlyVisible: Bool
    public var activeDisplayID: UInt32?
    public var pointerLocalPoint: CGPoint?
    public var activeClickBursts: [ClickBurst]
    public var holdResizeGesture: HoldResizeGestureState?
    public var holdArrowGesture: HoldArrowGestureState?

    public var isHoldResizeVisible: Bool {
        holdResizeGesture?.isVisible == true
    }

    public var isHoldArrowVisible: Bool {
        holdArrowGesture?.isVisible == true
    }

    public var isAnyOverlayEnabled: Bool {
        isHighlighterEnabled || isSpotlightEnabled || isMagnificationEnabled || isAnnotationEnabled || isHoldResizeVisible || isHoldArrowVisible
    }

    public var shouldRegisterResizeShortcuts: Bool {
        isHighlighterEnabled || isSpotlightEnabled || isMagnificationEnabled
    }

    public var shouldRegisterZoomShortcuts: Bool {
        isMagnificationEnabled
    }

    public init(
        isHighlighterEnabled: Bool = false,
        isSpotlightEnabled: Bool = false,
        isMagnificationEnabled: Bool = false,
        isAnnotationEnabled: Bool = false,
        isWhiteboardEnabled: Bool = false,
        isHaloCurrentlyVisible: Bool = false,
        activeDisplayID: UInt32? = nil,
        pointerLocalPoint: CGPoint? = nil,
        activeClickBursts: [ClickBurst] = [],
        holdResizeGesture: HoldResizeGestureState? = nil,
        holdArrowGesture: HoldArrowGestureState? = nil
    ) {
        self.isHighlighterEnabled = isHighlighterEnabled
        self.isSpotlightEnabled = isSpotlightEnabled
        self.isMagnificationEnabled = isMagnificationEnabled
        self.isAnnotationEnabled = isAnnotationEnabled
        self.isWhiteboardEnabled = isWhiteboardEnabled
        self.isHaloCurrentlyVisible = isHaloCurrentlyVisible
        self.activeDisplayID = activeDisplayID
        self.pointerLocalPoint = pointerLocalPoint
        self.activeClickBursts = activeClickBursts
        self.holdResizeGesture = holdResizeGesture
        self.holdArrowGesture = holdArrowGesture
    }
}

/// Pure, deterministic state machine coordinating pointer visibility, idle hiding,
/// click bursts, feature toggles, and input monitoring requirements.
public struct OverlayStateMachine: Sendable {
    public private(set) var snapshot: OverlayStateSnapshot
    public private(set) var lastPointerMoveTime: TimeInterval?

    public init(snapshot: OverlayStateSnapshot = OverlayStateSnapshot()) {
        self.snapshot = snapshot
        self.lastPointerMoveTime = nil
    }

    public func shouldMonitorMouseMovement(haloSettings: HaloSettings) -> Bool {
        if snapshot.holdResizeGesture != nil || snapshot.holdArrowGesture != nil {
            return true
        }
        if snapshot.isSpotlightEnabled || snapshot.isMagnificationEnabled {
            return true
        }
        guard snapshot.isHighlighterEnabled else { return false }
        switch haloSettings.visibilityMode {
        case .alwaysVisible, .whileMoving:
            return true
        case .clicksOnly:
            return false
        }
    }

    public func shouldMonitorMouseClicks(haloSettings: HaloSettings) -> Bool {
        snapshot.isHighlighterEnabled && (haloSettings.animateClickFeedback || haloSettings.visibilityMode == .clicksOnly)
    }

    public func needsContinuousRefresh(now: TimeInterval, haloSettings: HaloSettings) -> Bool {
        if snapshot.holdResizeGesture != nil || snapshot.holdArrowGesture != nil {
            return true
        }
        if !snapshot.isAnyOverlayEnabled {
            return false
        }
        if snapshot.isMagnificationEnabled {
            return true
        }
        if !snapshot.activeClickBursts.isEmpty {
            return true
        }
        if let lastMove = lastPointerMoveTime, (now - lastMove) < 0.15 {
            return shouldMonitorMouseMovement(haloSettings: haloSettings)
        }
        return false
    }

    // MARK: - Hold ⌘+⇧ Drag-to-Highlight Gesture

    public static let holdActivationDelay: TimeInterval = 0.12
    public static let holdDragActivationDistance: CGFloat = 4.0

    public mutating func beginHoldResizeGesture(
        displayID: UInt32,
        anchorLocalPoint: CGPoint,
        now: TimeInterval,
        haloSettings: HaloSettings
    ) {
        guard snapshot.holdResizeGesture == nil else { return }
        let initialExtent: CGFloat = snapshot.isHighlighterEnabled ? haloSettings.diameter : 24.0
        let initialRect = CGRect(
            x: anchorLocalPoint.x - initialExtent / 2.0,
            y: anchorLocalPoint.y - initialExtent / 2.0,
            width: initialExtent,
            height: initialExtent
        )
        snapshot.holdResizeGesture = HoldResizeGestureState(
            displayID: displayID,
            anchorLocalPoint: anchorLocalPoint,
            liveRect: initialRect,
            isVisible: snapshot.isHighlighterEnabled,
            didDragResize: false,
            startedAt: now
        )
        snapshot.activeDisplayID = displayID
        snapshot.pointerLocalPoint = anchorLocalPoint
    }

    public mutating func updateHoldResizeGesture(
        cursorInAnchorDisplayLocalPoint cursorPoint: CGPoint,
        now: TimeInterval
    ) {
        guard var gesture = snapshot.holdResizeGesture else { return }
        let distance = hypot(
            cursorPoint.x - gesture.anchorLocalPoint.x,
            cursorPoint.y - gesture.anchorLocalPoint.y
        )

        if distance >= Self.holdDragActivationDistance {
            gesture.isVisible = true
            gesture.didDragResize = true
            gesture.liveRect = HoldResizeGestureState.rectForDrag(
                from: gesture.anchorLocalPoint,
                to: cursorPoint
            )
        } else if (now - gesture.startedAt) >= Self.holdActivationDelay {
            gesture.isVisible = true
        }

        snapshot.holdResizeGesture = gesture
    }

    /// Ends the hold gesture cleanly, returning to normal pointer tracking if Highlighter is ON
    /// or hiding cleanly if Highlighter was OFF.
    public mutating func endHoldResizeGesture(
        currentDisplayID: UInt32?,
        currentLocalPoint: CGPoint?,
        now: TimeInterval,
        haloSettings: HaloSettings
    ) {
        guard snapshot.holdResizeGesture != nil else { return }
        snapshot.holdResizeGesture = nil

        if let currentDisplayID, let currentLocalPoint {
            snapshot.activeDisplayID = currentDisplayID
            snapshot.pointerLocalPoint = currentLocalPoint
        }

        if snapshot.isHighlighterEnabled {
            lastPointerMoveTime = now
        } else {
            snapshot.isHaloCurrentlyVisible = false
        }
    }

    // MARK: - Hold Fn+Control Live Tapered Arrow Gesture

    public static let arrowDragActivationDistance: CGFloat = 8.0

    public mutating func beginHoldArrowGesture(
        displayID: UInt32,
        startLocalPoint: CGPoint
    ) {
        guard snapshot.holdArrowGesture == nil else { return }
        snapshot.holdArrowGesture = HoldArrowGestureState(
            displayID: displayID,
            startLocalPoint: startLocalPoint,
            endLocalPoint: startLocalPoint,
            isVisible: false
        )
        snapshot.activeDisplayID = displayID
        snapshot.pointerLocalPoint = startLocalPoint
    }

    public mutating func updateHoldArrowGesture(
        cursorInAnchorDisplayLocalPoint cursorPoint: CGPoint
    ) {
        guard var gesture = snapshot.holdArrowGesture else { return }
        gesture.endLocalPoint = cursorPoint
        let distance = hypot(
            cursorPoint.x - gesture.startLocalPoint.x,
            cursorPoint.y - gesture.startLocalPoint.y
        )
        gesture.isVisible = distance >= Self.arrowDragActivationDistance
        snapshot.holdArrowGesture = gesture
    }

    public mutating func endHoldArrowGesture(
        currentDisplayID: UInt32?,
        currentLocalPoint: CGPoint?,
        now: TimeInterval
    ) {
        guard snapshot.holdArrowGesture != nil else { return }
        snapshot.holdArrowGesture = nil

        if let currentDisplayID, let currentLocalPoint {
            snapshot.activeDisplayID = currentDisplayID
            snapshot.pointerLocalPoint = currentLocalPoint
        }

        if snapshot.isHighlighterEnabled {
            lastPointerMoveTime = now
        } else {
            snapshot.isHaloCurrentlyVisible = false
        }
    }

    public mutating func setHighlighterEnabled(
        _ enabled: Bool,
        now: TimeInterval,
        haloSettings: HaloSettings,
        currentDisplayID: UInt32?,
        currentLocalPoint: CGPoint?
    ) {
        snapshot.isHighlighterEnabled = enabled
        if enabled {
            snapshot.activeDisplayID = currentDisplayID
            snapshot.pointerLocalPoint = currentLocalPoint
            switch haloSettings.visibilityMode {
            case .alwaysVisible:
                snapshot.isHaloCurrentlyVisible = true
            case .whileMoving:
                snapshot.isHaloCurrentlyVisible = true
                lastPointerMoveTime = now
            case .clicksOnly:
                snapshot.isHaloCurrentlyVisible = false
            }
        } else {
            snapshot.isHaloCurrentlyVisible = false
            snapshot.activeClickBursts.removeAll()
            lastPointerMoveTime = nil
        }
    }

    public mutating func applyVisibilityModeChange(
        to mode: VisibilityMode,
        now: TimeInterval
    ) {
        guard snapshot.isHighlighterEnabled else {
            snapshot.isHaloCurrentlyVisible = false
            return
        }
        switch mode {
        case .alwaysVisible:
            snapshot.isHaloCurrentlyVisible = true
        case .whileMoving:
            snapshot.isHaloCurrentlyVisible = true
            lastPointerMoveTime = now
        case .clicksOnly:
            snapshot.isHaloCurrentlyVisible = false
        }
    }

    public mutating func setSpotlightEnabled(
        _ enabled: Bool,
        currentDisplayID: UInt32?,
        currentLocalPoint: CGPoint?
    ) {
        snapshot.isSpotlightEnabled = enabled
        if enabled {
            snapshot.activeDisplayID = currentDisplayID
            snapshot.pointerLocalPoint = currentLocalPoint
        }
    }

    public mutating func setMagnificationEnabled(
        _ enabled: Bool,
        currentDisplayID: UInt32?,
        currentLocalPoint: CGPoint?
    ) {
        snapshot.isMagnificationEnabled = enabled
        if enabled {
            snapshot.activeDisplayID = currentDisplayID
            snapshot.pointerLocalPoint = currentLocalPoint
        }
    }

    public mutating func setAnnotationEnabled(_ enabled: Bool, currentDisplayID: UInt32?) {
        snapshot.isAnnotationEnabled = enabled
        if enabled {
            snapshot.activeDisplayID = currentDisplayID
        } else {
            snapshot.isWhiteboardEnabled = false
        }
    }

    public mutating func setWhiteboardEnabled(_ enabled: Bool, currentDisplayID: UInt32?) {
        if enabled && !snapshot.isAnnotationEnabled {
            snapshot.isAnnotationEnabled = true
            snapshot.activeDisplayID = currentDisplayID
        }
        snapshot.isWhiteboardEnabled = enabled
    }

    public mutating func handlePointerMove(
        displayID: UInt32,
        localPoint: CGPoint,
        now: TimeInterval,
        haloSettings: HaloSettings
    ) {
        guard snapshot.isAnyOverlayEnabled else { return }
        snapshot.activeDisplayID = displayID
        snapshot.pointerLocalPoint = localPoint
        lastPointerMoveTime = now

        if snapshot.isHighlighterEnabled {
            switch haloSettings.visibilityMode {
            case .alwaysVisible:
                snapshot.isHaloCurrentlyVisible = true
            case .whileMoving:
                snapshot.isHaloCurrentlyVisible = true
            case .clicksOnly:
                snapshot.isHaloCurrentlyVisible = false
            }
        }
    }

    public mutating func handleClick(
        kind: ClickKind,
        displayID: UInt32,
        localPoint: CGPoint,
        now: TimeInterval,
        haloSettings: HaloSettings,
        reducedMotion: Bool
    ) {
        guard snapshot.isHighlighterEnabled else { return }
        guard haloSettings.animateClickFeedback || haloSettings.visibilityMode == .clicksOnly else { return }

        let duration: TimeInterval = reducedMotion ? 0.42 : 0.36
        let burst = ClickBurst(
            displayID: displayID,
            localPoint: localPoint,
            kind: kind,
            startTime: now,
            duration: duration
        )
        snapshot.activeClickBursts.append(burst)
        // Keep bursts bounded in case of rapid clicking.
        if snapshot.activeClickBursts.count > 16 {
            snapshot.activeClickBursts.removeFirst(snapshot.activeClickBursts.count - 16)
        }
    }

    /// Advances idle hiding, hold-gesture delay activation, and expires finished click bursts.
    public mutating func tick(now: TimeInterval, haloSettings: HaloSettings) {
        if var gesture = snapshot.holdResizeGesture, !gesture.isVisible {
            if (now - gesture.startedAt) >= Self.holdActivationDelay {
                gesture.isVisible = true
                snapshot.holdResizeGesture = gesture
            }
        }

        if !snapshot.activeClickBursts.isEmpty {
            snapshot.activeClickBursts.removeAll { $0.isExpired(at: now) }
        }

        guard snapshot.isHighlighterEnabled else {
            snapshot.isHaloCurrentlyVisible = false
            return
        }

        switch haloSettings.visibilityMode {
        case .alwaysVisible:
            snapshot.isHaloCurrentlyVisible = true
        case .whileMoving:
            if snapshot.holdResizeGesture != nil || snapshot.holdArrowGesture != nil {
                snapshot.isHaloCurrentlyVisible = true
            } else if let lastMove = lastPointerMoveTime, (now - lastMove) >= haloSettings.idleHideDelay {
                snapshot.isHaloCurrentlyVisible = false
            }
        case .clicksOnly:
            snapshot.isHaloCurrentlyVisible = false
        }
    }

    /// Computes when the idle timer should next fire for `.whileMoving`, if applicable.
    public func nextIdleDeadline(haloSettings: HaloSettings) -> TimeInterval? {
        guard snapshot.isHighlighterEnabled,
              haloSettings.visibilityMode == .whileMoving,
              snapshot.isHaloCurrentlyVisible,
              let lastMove = lastPointerMoveTime else {
            return nil
        }
        return lastMove + haloSettings.idleHideDelay
    }
}
