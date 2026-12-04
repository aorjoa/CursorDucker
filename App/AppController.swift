import AppKit
import Combine
import CursorDuckerCore
import SwiftUI

/// Lightweight UI-observable active feature flags.
/// Deliberately excludes high-frequency pointer coordinates and click bursts so SwiftUI
/// never re-renders during 120 Hz mouse movement!
public struct ActiveOverlayFlags: Equatable, Sendable {
    public var isHighlighterEnabled: Bool = false
    public var isSpotlightEnabled: Bool = false
    public var isMagnificationEnabled: Bool = false
    public var isAnnotationEnabled: Bool = false
    public var isWhiteboardEnabled: Bool = false

    public var isAnyOverlayEnabled: Bool {
        isHighlighterEnabled || isSpotlightEnabled || isMagnificationEnabled || isAnnotationEnabled
    }

    public var activeCount: Int {
        [isHighlighterEnabled, isSpotlightEnabled, isMagnificationEnabled, isAnnotationEnabled].filter { $0 }.count
    }

    public init(from snapshot: OverlayStateSnapshot = OverlayStateSnapshot()) {
        self.isHighlighterEnabled = snapshot.isHighlighterEnabled
        self.isSpotlightEnabled = snapshot.isSpotlightEnabled
        self.isMagnificationEnabled = snapshot.isMagnificationEnabled
        self.isAnnotationEnabled = snapshot.isAnnotationEnabled
        self.isWhiteboardEnabled = snapshot.isWhiteboardEnabled
    }
}

/// Central `@MainActor` application coordinator connecting `SettingsStore`, `OverlayStateMachine`,
/// `HotKeyManager`, `PointerEventMonitor`, `DisplayRefreshDriver`, and `DisplayOverlayCoordinator`.
@MainActor
public final class AppController: ObservableObject {
    @Published public private(set) var settings: AppSettings
    @Published public private(set) var activeFlags: ActiveOverlayFlags
    @Published public private(set) var statusMessage: String?

    /// Non-published hot-path snapshot read directly by overlay views at 60/120 Hz.
    public var snapshot: OverlayStateSnapshot { stateMachine.snapshot }

    public let settingsStore: SettingsStore
    public let overlayCoordinator: DisplayOverlayCoordinator
    public let pointerMonitor: PointerEventMonitor
    public let modifierGestureMonitor: ModifierGestureMonitor
    public private(set) var hotKeyManager: HotKeyManager!
    public private(set) var refreshDriver: DisplayRefreshDriver!

    private var stateMachine: OverlayStateMachine
    private var idleTimer: Timer?
    private var pendingSettingsSaveWorkItem: DispatchWorkItem?
    private var lastRenderedDisplayID: CGDirectDisplayID?

    // Extension closures wired by Milestones 2, 3, and 4 controllers
    public var onRenderMotionLayers: ((OverlayStateSnapshot, AppSettings) -> Void)?
    public var onSyncSettingsOrToggle: ((OverlayStateSnapshot, AppSettings) -> Void)?
    public var onToggleSpotlightHook: ((Bool) -> Void)?
    public var onToggleMagnificationHook: ((Bool) -> Void)?
    public var onToggleAnnotationHook: ((Bool) -> Void)?
    public var onToggleWhiteboardHook: ((Bool) -> Void)?
    public var onCaptureScreenshotHook: ((Bool) -> Void)? // true = copy to clipboard, false = save to disk
    public var onOpenSettings: (() -> Void)?
    public var onOpenSharingGuide: (() -> Void)?
    public var onAppIconVisibilityChanged: ((AppPreferences) -> Void)?

    public init(settingsStore: SettingsStore = SettingsStore()) {
        self.settingsStore = settingsStore
        let loaded = settingsStore.load()
        self.settings = loaded
        self.stateMachine = OverlayStateMachine()
        self.activeFlags = ActiveOverlayFlags(from: stateMachine.snapshot)
        self.overlayCoordinator = DisplayOverlayCoordinator()
        self.pointerMonitor = PointerEventMonitor()
        self.modifierGestureMonitor = ModifierGestureMonitor()

        self.hotKeyManager = HotKeyManager { [weak self] action in
            self?.handleShortcutAction(action)
        }

        self.refreshDriver = DisplayRefreshDriver { [weak self] in
            self?.handleDisplayFrame()
        }

        setupCallbacks()
        syncHotKeys()
        syncModifierGestureMonitor()
    }

    public var isHighlighterEnabled: Bool { activeFlags.isHighlighterEnabled }
    public var isSpotlightEnabled: Bool { activeFlags.isSpotlightEnabled }
    public var isMagnificationEnabled: Bool { activeFlags.isMagnificationEnabled }
    public var isAnnotationEnabled: Bool { activeFlags.isAnnotationEnabled }
    public var isWhiteboardEnabled: Bool { activeFlags.isWhiteboardEnabled }

    public var effectiveReducedMotion: Bool {
        settings.halo.useStationaryClickIndicator || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    // MARK: - Feature Toggles

    public func toggleHighlighter() {
        setHighlighterEnabled(!stateMachine.snapshot.isHighlighterEnabled)
    }

    public func setHighlighterEnabled(_ enabled: Bool) {
        let now = Date.timeIntervalSinceReferenceDate
        let resolved = overlayCoordinator.resolve(globalPoint: NSEvent.mouseLocation)
        stateMachine.setHighlighterEnabled(
            enabled,
            now: now,
            haloSettings: settings.halo,
            currentDisplayID: resolved?.0.id,
            currentLocalPoint: resolved?.1
        )
        syncRuntimeAfterStateChange(now: now)
    }

    public func toggleSpotlight() {
        setSpotlightEnabled(!stateMachine.snapshot.isSpotlightEnabled)
    }

    public func setSpotlightEnabled(_ enabled: Bool) {
        let now = Date.timeIntervalSinceReferenceDate
        let resolved = overlayCoordinator.resolve(globalPoint: NSEvent.mouseLocation)
        stateMachine.setSpotlightEnabled(
            enabled,
            currentDisplayID: resolved?.0.id,
            currentLocalPoint: resolved?.1
        )
        onToggleSpotlightHook?(enabled)
        syncRuntimeAfterStateChange(now: now)
    }

    public func toggleMagnification() {
        setMagnificationEnabled(!stateMachine.snapshot.isMagnificationEnabled)
    }

    public func setMagnificationEnabled(_ enabled: Bool) {
        let now = Date.timeIntervalSinceReferenceDate
        let resolved = overlayCoordinator.resolve(globalPoint: NSEvent.mouseLocation)
        stateMachine.setMagnificationEnabled(
            enabled,
            currentDisplayID: resolved?.0.id,
            currentLocalPoint: resolved?.1
        )
        onToggleMagnificationHook?(enabled)
        syncRuntimeAfterStateChange(now: now)
    }

    public func toggleAnnotation() {
        setAnnotationEnabled(!stateMachine.snapshot.isAnnotationEnabled)
    }

    public func setAnnotationEnabled(_ enabled: Bool) {
        let now = Date.timeIntervalSinceReferenceDate
        let resolved = overlayCoordinator.resolve(globalPoint: NSEvent.mouseLocation)
        stateMachine.setAnnotationEnabled(enabled, currentDisplayID: resolved?.0.id)
        onToggleAnnotationHook?(enabled)
        syncRuntimeAfterStateChange(now: now)
    }

    public func toggleWhiteboard() {
        setWhiteboardEnabled(!stateMachine.snapshot.isWhiteboardEnabled)
    }

    public func setWhiteboardEnabled(_ enabled: Bool) {
        let now = Date.timeIntervalSinceReferenceDate
        let wasAnnotationEnabled = stateMachine.snapshot.isAnnotationEnabled
        let resolved = overlayCoordinator.resolve(globalPoint: NSEvent.mouseLocation)
        stateMachine.setWhiteboardEnabled(enabled, currentDisplayID: resolved?.0.id)

        // If enabling Whiteboard automatically entered Annotation mode, start the annotation session too!
        if enabled && !wasAnnotationEnabled && stateMachine.snapshot.isAnnotationEnabled {
            onToggleAnnotationHook?(true)
        }
        onToggleWhiteboardHook?(enabled)
        syncRuntimeAfterStateChange(now: now)
    }

    public func disableAllOverlays() {
        setHighlighterEnabled(false)
        setSpotlightEnabled(false)
        setMagnificationEnabled(false)
        setAnnotationEnabled(false)
    }

    public func flushPendingSettingsSave() {
        pendingSettingsSaveWorkItem?.cancel()
        pendingSettingsSaveWorkItem = nil
        settingsStore.save(settings)
    }

    public func showTemporaryStatus(_ message: String) {
        statusMessage = message
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            if self?.statusMessage == message {
                self?.statusMessage = nil
            }
        }
    }

    // MARK: - Settings Updates (Debounced Disk Persistence for Silky Sliders)

    public func updateSettings(_ transform: (inout AppSettings) -> Void) {
        let previousVisibilityMode = settings.halo.visibilityMode
        let previousShortcuts = settings.shortcuts
        let previousPrefs = settings.preferences

        var updated = settings
        transform(&updated)
        guard updated != settings else { return }
        settings = updated

        scheduleDebouncedSettingsSave()

        let now = Date.timeIntervalSinceReferenceDate
        if updated.halo.visibilityMode != previousVisibilityMode {
            stateMachine.applyVisibilityModeChange(to: updated.halo.visibilityMode, now: now)
        }
        if updated.shortcuts != previousShortcuts {
            syncHotKeys()
        }
        if updated.preferences != previousPrefs {
            onAppIconVisibilityChanged?(updated.preferences)
        }

        syncRuntimeAfterStateChange(now: now)
    }

    public func resetSettingsToDefaults() {
        pendingSettingsSaveWorkItem?.cancel()
        pendingSettingsSaveWorkItem = nil
        let reset = settingsStore.resetToDefaults()
        settings = reset
        let now = Date.timeIntervalSinceReferenceDate
        stateMachine.applyVisibilityModeChange(to: reset.halo.visibilityMode, now: now)
        syncHotKeys()
        onAppIconVisibilityChanged?(reset.preferences)
        syncRuntimeAfterStateChange(now: now)
    }

    private func scheduleDebouncedSettingsSave() {
        pendingSettingsSaveWorkItem?.cancel()
        let snapshotToSave = settings
        let store = settingsStore
        let item = DispatchWorkItem {
            store.save(snapshotToSave)
        }
        pendingSettingsSaveWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: item)
    }

    // MARK: - Dynamic Resize & Zoom

    public func adjustActiveSize(deltaSign: CGFloat) {
        if stateMachine.snapshot.isMagnificationEnabled {
            updateSettings {
                $0.magnification.lensDiameter = MagnificationSettings.clampLensDiameter(
                    $0.magnification.lensDiameter + deltaSign * MagnificationSettings.lensResizeStep
                )
            }
        } else if stateMachine.snapshot.isSpotlightEnabled {
            updateSettings {
                $0.spotlight.diameter = SpotlightSettings.clampDiameter(
                    $0.spotlight.diameter + deltaSign * SpotlightSettings.resizeStep
                )
            }
        } else if stateMachine.snapshot.isHighlighterEnabled {
            if settings.halo.funPointer != .none && !settings.halo.showHaloWithFunPointer {
                updateSettings {
                    $0.halo.funPointerScale = HaloSettings.clampFunPointerScale(
                        $0.halo.funPointerScale + deltaSign * 0.15
                    )
                }
            } else {
                updateSettings {
                    $0.halo.diameter = HaloSettings.clampDiameter(
                        $0.halo.diameter + deltaSign * HaloSettings.resizeStep
                    )
                }
            }
        }
    }

    public func adjustMagnificationZoom(deltaSign: CGFloat) {
        guard stateMachine.snapshot.isMagnificationEnabled else { return }
        updateSettings {
            $0.magnification.zoomFactor = MagnificationSettings.clampZoomFactor(
                $0.magnification.zoomFactor + deltaSign * MagnificationSettings.zoomStep
            )
        }
    }

    // MARK: - VSync-Paced Rendering Pipeline (Zero SwiftUI Re-renders on Move)

    private func setupCallbacks() {
        pointerMonitor.onPointerMove = { [weak self] globalPoint in
            self?.handlePointerMove(globalPoint: globalPoint)
        }

        pointerMonitor.onClick = { [weak self] kind, globalPoint in
            self?.handleClick(kind: kind, globalPoint: globalPoint)
        }

        modifierGestureMonitor.onCommandShiftChanged = { [weak self] isHeld in
            self?.handleCommandShiftHoldChanged(isHeld)
        }

        modifierGestureMonitor.onFnControlChanged = { [weak self] isHeld in
            self?.handleFnControlHoldChanged(isHeld)
        }

        overlayCoordinator.onSlotsChanged = { [weak self] in
            guard let self else { return }
            self.overlayCoordinator.ensurePanelsVisibleForActiveSpace(
                anyOverlayEnabled: self.stateMachine.snapshot.isAnyOverlayEnabled
            )
            self.renderMotionFrame(now: Date.timeIntervalSinceReferenceDate)
        }
    }

    private func handleCommandShiftHoldChanged(_ isHeld: Bool) {
        let now = Date.timeIntervalSinceReferenceDate
        let globalPoint = NSEvent.mouseLocation

        if isHeld {
            guard settings.halo.holdCommandShiftToHighlight, !stateMachine.snapshot.isAnnotationEnabled else {
                return
            }
            guard let (display, localPoint) = overlayCoordinator.resolve(globalPoint: globalPoint) else {
                return
            }
            stateMachine.beginHoldResizeGesture(
                displayID: display.id,
                anchorLocalPoint: localPoint,
                now: now,
                haloSettings: settings.halo
            )
            ensureRefreshDriverState(now: now, activeDisplayID: display.id)
            renderMotionFrame(now: now)
        } else {
            let resolved = overlayCoordinator.resolve(globalPoint: globalPoint)
            stateMachine.endHoldResizeGesture(
                currentDisplayID: resolved?.0.id,
                currentLocalPoint: resolved?.1,
                now: now,
                haloSettings: settings.halo
            )
            ensureRefreshDriverState(now: now, activeDisplayID: stateMachine.snapshot.activeDisplayID)
            renderMotionFrame(now: now)
        }
    }

    private func handleFnControlHoldChanged(_ isHeld: Bool) {
        let now = Date.timeIntervalSinceReferenceDate
        let globalPoint = NSEvent.mouseLocation

        if isHeld {
            guard settings.halo.holdFnControlForArrow, !stateMachine.snapshot.isAnnotationEnabled else {
                return
            }
            guard let (display, localPoint) = overlayCoordinator.resolve(globalPoint: globalPoint) else {
                return
            }
            stateMachine.beginHoldArrowGesture(
                displayID: display.id,
                startLocalPoint: localPoint
            )
            ensureRefreshDriverState(now: now, activeDisplayID: display.id)
            renderMotionFrame(now: now)
        } else {
            let resolved = overlayCoordinator.resolve(globalPoint: globalPoint)
            stateMachine.endHoldArrowGesture(
                currentDisplayID: resolved?.0.id,
                currentLocalPoint: resolved?.1,
                now: now
            )
            ensureRefreshDriverState(now: now, activeDisplayID: stateMachine.snapshot.activeDisplayID)
            renderMotionFrame(now: now)
        }
    }

    private func handleShortcutAction(_ action: ShortcutAction) {
        switch action {
        case .toggleHighlighter: toggleHighlighter()
        case .toggleSpotlight: toggleSpotlight()
        case .toggleMagnification: toggleMagnification()
        case .toggleAnnotation: toggleAnnotation()
        case .toggleWhiteboard: toggleWhiteboard()
        case .captureScreenshot: onCaptureScreenshotHook?(false)
        case .copyScreenshot: onCaptureScreenshotHook?(true)
        case .increaseSize: adjustActiveSize(deltaSign: 1)
        case .decreaseSize: adjustActiveSize(deltaSign: -1)
        case .increaseZoom: adjustMagnificationZoom(deltaSign: 1)
        case .decreaseZoom: adjustMagnificationZoom(deltaSign: -1)
        }
    }

    private func handlePointerMove(globalPoint: CGPoint) {
        modifierGestureMonitor.evaluateFlags(NSEvent.modifierFlags)
        let now = Date.timeIntervalSinceReferenceDate

        if let arrow = stateMachine.snapshot.holdArrowGesture,
           let anchorSlot = overlayCoordinator.slot(for: arrow.displayID) {
            let localInAnchor = DisplayGeometry.localPoint(fromGlobal: globalPoint, in: anchorSlot.descriptor)
            stateMachine.updateHoldArrowGesture(cursorInAnchorDisplayLocalPoint: localInAnchor)
            ensureRefreshDriverState(now: now, activeDisplayID: arrow.displayID)
            if !refreshDriver.isRunning {
                renderMotionFrame(now: now)
            }
            return
        }

        if let gesture = stateMachine.snapshot.holdResizeGesture,
           let anchorSlot = overlayCoordinator.slot(for: gesture.displayID) {
            let localInAnchor = DisplayGeometry.localPoint(fromGlobal: globalPoint, in: anchorSlot.descriptor)
            stateMachine.updateHoldResizeGesture(cursorInAnchorDisplayLocalPoint: localInAnchor, now: now)
            ensureRefreshDriverState(now: now, activeDisplayID: gesture.displayID)
            if !refreshDriver.isRunning {
                renderMotionFrame(now: now)
            }
            return
        }

        guard let (display, localPoint) = overlayCoordinator.resolve(globalPoint: globalPoint) else {
            return
        }
        let wasRunning = refreshDriver.isRunning

        stateMachine.handlePointerMove(
            displayID: display.id,
            localPoint: localPoint,
            now: now,
            haloSettings: settings.halo
        )

        ensureIdleTimerArmedIfNeeded(now: now)

        // If the display changed while moving, switch the displayLink to match the active monitor's refresh rate.
        if lastRenderedDisplayID != display.id && refreshDriver.isRunning {
            refreshDriver.stop()
        }
        lastRenderedDisplayID = display.id

        ensureRefreshDriverState(now: now, activeDisplayID: display.id)

        // Render immediately on wake-from-idle for 0-frame first-motion responsiveness;
        // subsequent high-rate mouse moves coalesce cleanly into the VSync displayLink callback!
        if !wasRunning {
            renderMotionFrame(now: now)
        }
    }

    private func handleClick(kind: ClickKind, globalPoint: CGPoint) {
        guard let (display, localPoint) = overlayCoordinator.resolve(globalPoint: globalPoint) else {
            return
        }
        let now = Date.timeIntervalSinceReferenceDate
        stateMachine.handleClick(
            kind: kind,
            displayID: display.id,
            localPoint: localPoint,
            now: now,
            haloSettings: settings.halo,
            reducedMotion: effectiveReducedMotion
        )
        ensureRefreshDriverState(now: now, activeDisplayID: display.id)
        renderMotionFrame(now: now)
    }

    private func handleDisplayFrame() {
        let now = Date.timeIntervalSinceReferenceDate
        modifierGestureMonitor.evaluateFlags(NSEvent.modifierFlags)

        if let arrow = stateMachine.snapshot.holdArrowGesture,
           let anchorSlot = overlayCoordinator.slot(for: arrow.displayID) {
            let localInAnchor = DisplayGeometry.localPoint(
                fromGlobal: NSEvent.mouseLocation,
                in: anchorSlot.descriptor
            )
            stateMachine.updateHoldArrowGesture(cursorInAnchorDisplayLocalPoint: localInAnchor)
        } else if let gesture = stateMachine.snapshot.holdResizeGesture,
           let anchorSlot = overlayCoordinator.slot(for: gesture.displayID) {
            let localInAnchor = DisplayGeometry.localPoint(
                fromGlobal: NSEvent.mouseLocation,
                in: anchorSlot.descriptor
            )
            stateMachine.updateHoldResizeGesture(cursorInAnchorDisplayLocalPoint: localInAnchor, now: now)
        } else if stateMachine.shouldMonitorMouseMovement(haloSettings: settings.halo) {
            // Sample NSEvent.mouseLocation right at VSync for minimal cursor-to-photon latency.
            if let (display, localPoint) = overlayCoordinator.resolve(globalPoint: NSEvent.mouseLocation) {
                if display.id != stateMachine.snapshot.activeDisplayID ||
                   localPoint != stateMachine.snapshot.pointerLocalPoint {
                    stateMachine.handlePointerMove(
                        displayID: display.id,
                        localPoint: localPoint,
                        now: now,
                        haloSettings: settings.halo
                    )
                    ensureIdleTimerArmedIfNeeded(now: now)
                }
            }
        }

        stateMachine.tick(now: now, haloSettings: settings.halo)
        renderMotionFrame(now: now)

        if !stateMachine.needsContinuousRefresh(now: now, haloSettings: settings.halo) {
            refreshDriver.stop()
        }
    }

    private func syncRuntimeAfterStateChange(now: TimeInterval) {
        let nextFlags = ActiveOverlayFlags(from: stateMachine.snapshot)
        if nextFlags != activeFlags {
            activeFlags = nextFlags
        }

        syncHotKeys()
        syncModifierGestureMonitor()

        pointerMonitor.updateMonitoring(
            trackMovement: stateMachine.shouldMonitorMouseMovement(haloSettings: settings.halo),
            trackClicks: stateMachine.shouldMonitorMouseClicks(haloSettings: settings.halo)
        )

        resetIdleTimer(now: now)
        ensureRefreshDriverState(now: now, activeDisplayID: stateMachine.snapshot.activeDisplayID)
        onSyncSettingsOrToggle?(stateMachine.snapshot, settings)
        renderMotionFrame(now: now)
    }

    private func syncModifierGestureMonitor() {
        let anyModifierGestureEnabled = settings.halo.holdCommandShiftToHighlight || settings.halo.holdFnControlForArrow
        let shouldEnable = anyModifierGestureEnabled && !stateMachine.snapshot.isAnnotationEnabled
        modifierGestureMonitor.setEnabled(shouldEnable)
    }

    private func syncHotKeys() {
        hotKeyManager.syncBindings(
            from: settings.shortcuts,
            enableResizeShortcuts: stateMachine.snapshot.shouldRegisterResizeShortcuts,
            enableZoomShortcuts: stateMachine.snapshot.shouldRegisterZoomShortcuts
        )
    }

    private func ensureRefreshDriverState(now: TimeInterval, activeDisplayID: CGDirectDisplayID?) {
        if stateMachine.needsContinuousRefresh(now: now, haloSettings: settings.halo) {
            let screen = activeDisplayID.flatMap { overlayCoordinator.screen(for: $0) } ?? NSScreen.main
            refreshDriver.start(on: screen)
        } else {
            refreshDriver.stop()
        }
    }

    /// Arms a single lazy idle timer without allocating/invalidating on every mouse move.
    /// When the timer fires, if the pointer moved more recently, it simply re-arms for the remaining delta.
    private func ensureIdleTimerArmedIfNeeded(now: TimeInterval) {
        guard idleTimer == nil else { return }
        guard let deadline = stateMachine.nextIdleDeadline(haloSettings: settings.halo) else { return }
        armIdleTimer(delay: max(0.03, deadline - now))
    }

    private func resetIdleTimer(now: TimeInterval) {
        idleTimer?.invalidate()
        idleTimer = nil
        if let deadline = stateMachine.nextIdleDeadline(haloSettings: settings.halo) {
            armIdleTimer(delay: max(0.03, deadline - now))
        }
    }

    private func armIdleTimer(delay: TimeInterval) {
        let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.idleTimer = nil
                let fireNow = Date.timeIntervalSinceReferenceDate
                if let deadline = self.stateMachine.nextIdleDeadline(haloSettings: self.settings.halo),
                   fireNow + 0.01 < deadline {
                    self.armIdleTimer(delay: max(0.03, deadline - fireNow))
                    return
                }
                self.stateMachine.tick(now: fireNow, haloSettings: self.settings.halo)
                self.renderMotionFrame(now: fireNow)
                if !self.stateMachine.needsContinuousRefresh(now: fireNow, haloSettings: self.settings.halo) {
                    self.refreshDriver.stop()
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        idleTimer = timer
    }

    private func renderMotionFrame(now: TimeInterval) {
        overlayCoordinator.renderHaloAndClicks(
            snapshot: stateMachine.snapshot,
            haloSettings: settings.halo,
            now: now,
            reducedMotion: effectiveReducedMotion
        )
        onRenderMotionLayers?(stateMachine.snapshot, settings)
    }
}
