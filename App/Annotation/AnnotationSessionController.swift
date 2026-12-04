import AppKit
import CursorDuckerCore

/// Manages Screen Annotation sessions on the active display while keeping other monitors free,
/// handling Fn / Interactive Mode / Caps Lock pass-through, previous-app focus restoration,
/// auto-erase timers, and screenshot export.
@MainActor
public final class AnnotationSessionController {
    private unowned let appController: AppController
    private unowned let coordinator: DisplayOverlayCoordinator
    private let exporter: ScreenshotExporter
    private lazy var hudController = AnnotationHUDController(
        appController: appController,
        onUndo: { [weak self] in self?.activeCanvas?.document.undo(); self?.activeCanvas?.needsDisplay = true },
        onRedo: { [weak self] in self?.activeCanvas?.document.redo(); self?.activeCanvas?.needsDisplay = true },
        onClear: { [weak self] in self?.activeCanvas?.document.clearAll(); self?.activeCanvas?.needsDisplay = true },
        onSaveScreenshot: { [weak self] in self?.exportScreenshot(copyToClipboard: false) },
        onCopyScreenshot: { [weak self] in self?.exportScreenshot(copyToClipboard: true) },
        onDone: { [weak self] in self?.appController.setAnnotationEnabled(false) }
    )

    private var annotatedDisplayID: CGDirectDisplayID?
    private var previousFrontmostApp: NSRunningApplication?
    private var isTypingText: Bool = false
    private nonisolated(unsafe) var flagsGlobalMonitor: Any?
    private nonisolated(unsafe) var flagsLocalMonitor: Any?
    private nonisolated(unsafe) var autoEraseTimer: Timer?

    public init(
        appController: AppController,
        coordinator: DisplayOverlayCoordinator,
        exporter: ScreenshotExporter
    ) {
        self.appController = appController
        self.coordinator = coordinator
        self.exporter = exporter

        for slot in coordinator.allSlots {
            attach(to: slot)
        }
    }

    deinit {
        if let flagsGlobalMonitor { NSEvent.removeMonitor(flagsGlobalMonitor) }
        if let flagsLocalMonitor { NSEvent.removeMonitor(flagsLocalMonitor) }
        autoEraseTimer?.invalidate()
    }

    public func attach(to slot: DisplayOverlayCoordinator.DisplayOverlaySlot) {
        guard slot.annotationHostView == nil else { return }
        let canvas = AnnotationCanvasView(frame: slot.rootView.bounds)
        canvas.autoresizingMask = [.width, .height]
        canvas.settings = appController.settings.annotation
        canvas.onSettingsUpdate = { [weak self] transform in
            self?.appController.updateSettings { transform(&$0.annotation) }
        }
        canvas.onRequestToggleWhiteboard = { [weak self] in
            self?.appController.toggleWhiteboard()
        }
        canvas.onRequestToggleShortcutHelp = { [weak self] in
            guard let self else { return }
            let screen = self.annotatedDisplayID.flatMap { self.coordinator.screen(for: $0) }
            self.hudController.toggleShortcutHelp(on: screen)
        }
        canvas.onRequestExitAnnotation = { [weak self] in
            self?.appController.setAnnotationEnabled(false)
        }
        canvas.onRequestCaptureScreenshot = { [weak self] copy in
            self?.exportScreenshot(copyToClipboard: copy)
        }
        canvas.onDocumentChanged = { [weak self] in
            self?.updateAutoEraseTimer()
        }
        canvas.onTextEditingStateChanged = { [weak self, weak slot] editing in
            self?.isTypingText = editing
            slot?.panel.allowsKeyFocusForTextAnnotation = editing
        }

        slot.rootView.addSubview(canvas, positioned: .below, relativeTo: slot.haloView)
        slot.annotationHostView = canvas
    }

    public var activeCanvas: AnnotationCanvasView? {
        guard let id = annotatedDisplayID,
              let slot = coordinator.slot(for: id) else { return nil }
        return slot.annotationHostView as? AnnotationCanvasView
    }

    public func setAnnotationEnabled(_ enabled: Bool, preferredDisplayID: CGDirectDisplayID?) {
        if enabled {
            // Remember the active app so focus returns cleanly when annotation ends.
            let frontmost = NSWorkspace.shared.frontmostApplication
            if frontmost?.processIdentifier != ProcessInfo.processInfo.processIdentifier {
                previousFrontmostApp = frontmost
            }

            let targetID = preferredDisplayID ?? coordinator.allSlots.first?.displayID
            annotatedDisplayID = targetID
            guard let targetID, let slot = coordinator.slot(for: targetID) else { return }
            attach(to: slot)

            if let canvas = slot.annotationHostView as? AnnotationCanvasView {
                canvas.settings = appController.settings.annotation
                canvas.isAnnotationActive = true
                canvas.isWhiteboardEnabled = appController.isWhiteboardEnabled
            }

            updateMouseInterception(flags: NSEvent.modifierFlags)
            installFlagsMonitors()

            if let screen = coordinator.screen(for: targetID) ?? NSScreen.main {
                hudController.show(
                    on: screen,
                    startHidden: appController.settings.annotation.startWithControlsHidden
                )
            }
            updateAutoEraseTimer()
        } else {
            removeFlagsMonitors()
            stopAutoEraseTimer()
            hudController.hideAll()

            for slot in coordinator.allSlots {
                slot.panel.allowsKeyFocusForTextAnnotation = false
                slot.panel.ignoresMouseEvents = true
                if let canvas = slot.annotationHostView as? AnnotationCanvasView {
                    canvas.commitInlineTextEditor()
                    canvas.isAnnotationActive = false
                    canvas.isWhiteboardEnabled = false
                    if !appController.settings.annotation.retainAcrossSessions {
                        canvas.document.clearAll()
                    }
                    canvas.needsDisplay = true
                }
            }

            annotatedDisplayID = nil

            // Restore keyboard focus to the presenter's previous app.
            if let prev = previousFrontmostApp, !prev.isTerminated {
                prev.activate()
            }
            previousFrontmostApp = nil
        }
    }

    public func syncSettings(_ settings: AppSettings, snapshot: OverlayStateSnapshot) {
        for slot in coordinator.allSlots {
            attach(to: slot)
            if let canvas = slot.annotationHostView as? AnnotationCanvasView {
                canvas.settings = settings.annotation
                canvas.isWhiteboardEnabled = snapshot.isWhiteboardEnabled && (slot.displayID == annotatedDisplayID)
                canvas.needsDisplay = true
            }
        }
        if snapshot.isAnnotationEnabled {
            updateMouseInterception(flags: NSEvent.modifierFlags)
            let screen = annotatedDisplayID.flatMap { coordinator.screen(for: $0) }
            hudController.refreshToolBadge(on: screen)
        }
    }

    public func exportScreenshot(copyToClipboard: Bool) {
        let targetID = annotatedDisplayID
            ?? appController.snapshot.activeDisplayID
            ?? coordinator.allSlots.first?.displayID
        guard let targetID, let slot = coordinator.slot(for: targetID) else { return }
        let doc = (slot.annotationHostView as? AnnotationCanvasView)?.document ?? AnnotationDocument()
        let isWhiteboard = appController.isWhiteboardEnabled
        let whiteboardColor = appController.settings.annotation.whiteboardColor
        let prefs = appController.settings.preferences

        Task { @MainActor [weak self] in
            guard let self else { return }
            let message = await self.exporter.export(
                displayID: targetID,
                displaySize: slot.descriptor.frame.size,
                backingScale: slot.descriptor.backingScaleFactor,
                document: doc,
                whiteboardEnabled: isWhiteboard,
                whiteboardColor: whiteboardColor,
                preferences: prefs,
                copyToClipboard: copyToClipboard
            )
            self.appController.showTemporaryStatus(message)
        }
    }

    // MARK: - Fn / Interactive Mode / Caps Lock Pass-Through

    private func installFlagsMonitors() {
        removeFlagsMonitors()
        flagsGlobalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            let flags = event.modifierFlags
            Task { @MainActor [weak self] in
                self?.updateMouseInterception(flags: flags)
            }
        }
        flagsLocalMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.updateMouseInterception(flags: event.modifierFlags)
            return event
        }
    }

    private func removeFlagsMonitors() {
        if let flagsGlobalMonitor {
            NSEvent.removeMonitor(flagsGlobalMonitor)
            self.flagsGlobalMonitor = nil
        }
        if let flagsLocalMonitor {
            NSEvent.removeMonitor(flagsLocalMonitor)
            self.flagsLocalMonitor = nil
        }
    }

    private func updateMouseInterception(flags: NSEvent.ModifierFlags) {
        guard let activeID = annotatedDisplayID, let slot = coordinator.slot(for: activeID) else { return }

        if isTypingText {
            slot.panel.ignoresMouseEvents = false
            return
        }

        let fnHeld = flags.contains(.function)
        let capsOn = appController.settings.annotation.capsLockToggleEnabled && flags.contains(.capsLock)
        let interactive = appController.settings.annotation.interactiveMode

        // Normal mode: capture clicks for drawing unless Fn is held (or Caps Lock toggle is ON).
        // Interactive mode: pass clicks through to underlying app until Fn is held (or Caps Lock toggle is ON).
        let passThrough = interactive ? !(fnHeld || capsOn) : (fnHeld || capsOn)
        slot.panel.ignoresMouseEvents = passThrough

        // Keep all other displays strictly pass-through so the user can interact with them independently.
        for otherSlot in coordinator.allSlots where otherSlot.displayID != activeID {
            otherSlot.panel.ignoresMouseEvents = true
        }
    }

    // MARK: - Auto-Erase Timer

    private func updateAutoEraseTimer() {
        let needsTimer = activeCanvas?.document.hasPendingAutoEraseItems() ?? false
        if needsTimer {
            if autoEraseTimer == nil {
                let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
                    Task { @MainActor [weak self] in
                        guard let self, let canvas = self.activeCanvas else { return }
                        let now = Date.timeIntervalSinceReferenceDate
                        _ = canvas.document.purgeExpired(at: now)
                        canvas.needsDisplay = true
                        if !canvas.document.hasPendingAutoEraseItems() {
                            self.stopAutoEraseTimer()
                        }
                    }
                }
                RunLoop.main.add(timer, forMode: .common)
                autoEraseTimer = timer
            }
        } else {
            stopAutoEraseTimer()
        }
    }

    private func stopAutoEraseTimer() {
        autoEraseTimer?.invalidate()
        autoEraseTimer = nil
    }
}
