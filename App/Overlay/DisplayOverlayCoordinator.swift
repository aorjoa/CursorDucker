import AppKit
import CursorDuckerCore

/// Manages one `OverlayPanel` per connected `NSScreen` (keyed by `CGDirectDisplayID`),
/// guaranteeing crisp mixed-DPI rendering, zero stranded overlays on hot-plug/Space changes,
/// and exact hotspot alignment across displays above or left of the main screen.
@MainActor
public final class DisplayOverlayCoordinator {
    @MainActor
    public final class DisplayOverlaySlot {
        public let displayID: CGDirectDisplayID
        public var descriptor: DisplayDescriptor
        public let panel: OverlayPanel
        public let rootView: NSView
        public let haloView: PointerHaloView

        // Hooks attached by Milestones 2, 3, and 4
        public var spotlightHostView: NSView?
        public var magnifierHostView: NSView?
        public var annotationHostView: NSView?

        public init(descriptor: DisplayDescriptor, panel: OverlayPanel) {
            self.displayID = descriptor.id
            self.descriptor = descriptor
            self.panel = panel

            let bounds = CGRect(origin: .zero, size: descriptor.frame.size)
            let root = PassthroughContainerView(frame: bounds)
            root.autoresizingMask = [.width, .height]

            let halo = PointerHaloView(frame: bounds)
            halo.autoresizingMask = [.width, .height]
            root.addSubview(halo)

            panel.contentView = root
            self.rootView = root
            self.haloView = halo
        }
    }

    private var slots: [CGDirectDisplayID: DisplayOverlaySlot] = [:]
    private nonisolated(unsafe) var screenObserver: NSObjectProtocol?
    private nonisolated(unsafe) var spaceObserver: NSObjectProtocol?

    public var onSlotsChanged: (() -> Void)?
    public var onSlotCreated: ((DisplayOverlaySlot) -> Void)?

    public init() {
        reconcileDisplays()
        installDisplayObservers()
    }

    deinit {
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
        if let spaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(spaceObserver)
        }
    }

    public var allSlots: [DisplayOverlaySlot] {
        Array(slots.values)
    }

    public func slot(for displayID: CGDirectDisplayID) -> DisplayOverlaySlot? {
        slots[displayID]
    }

    public var descriptors: [DisplayDescriptor] {
        slots.values.map(\.descriptor)
    }

    /// Resolves the current global AppKit pointer coordinate to its display and local point.
    public func resolve(globalPoint: CGPoint) -> (DisplayDescriptor, CGPoint)? {
        let allDescriptors = descriptors
        guard let active = DisplayGeometry.activeDisplay(containing: globalPoint, in: allDescriptors) else {
            return nil
        }
        let local = DisplayGeometry.localPoint(fromGlobal: globalPoint, in: active)
        return (active, local)
    }

    public func screen(for displayID: CGDirectDisplayID) -> NSScreen? {
        NSScreen.screens.first { Self.displayID(for: $0) == displayID }
    }

    /// Reconciles overlay panels with the current set of connected displays.
    /// Removes unplugged displays immediately so no stranded overlay can remain.
    public func reconcileDisplays(using screens: [NSScreen] = NSScreen.screens) {
        var liveIDs = Set<CGDirectDisplayID>()

        for screen in screens {
            let id = Self.displayID(for: screen)
            liveIDs.insert(id)
            let descriptor = DisplayDescriptor(
                id: id,
                frame: screen.frame,
                backingScaleFactor: screen.backingScaleFactor
            )

            if let existing = slots[id] {
                existing.descriptor = descriptor
                if existing.panel.frame != screen.frame {
                    existing.panel.setFrame(screen.frame, display: false)
                }
                existing.haloView.updateBackingScale()
            } else {
                let panel = OverlayPanel(contentRect: screen.frame)
                let slot = DisplayOverlaySlot(descriptor: descriptor, panel: panel)
                slots[id] = slot
                onSlotCreated?(slot)
            }
        }

        // Immediately close and remove any disconnected display panels.
        for existingID in Array(slots.keys) where !liveIDs.contains(existingID) {
            if let removed = slots.removeValue(forKey: existingID) {
                removed.haloView.clearAll()
                removed.panel.orderOut(nil)
                removed.panel.close()
            }
        }

        onSlotsChanged?()
    }

    /// Renders pointer halo and click bursts across all managed displays, hiding overlays completely
    /// when no features are active.
    public func renderHaloAndClicks(
        snapshot: OverlayStateSnapshot,
        haloSettings: HaloSettings,
        now: TimeInterval,
        reducedMotion: Bool
    ) {
        let anyOverlayActive = snapshot.isAnyOverlayEnabled

        for slot in slots.values {
            if !anyOverlayActive {
                slot.haloView.clearAll()
                slot.panel.orderOut(nil)
                continue
            }

            if !slot.panel.isVisible {
                slot.panel.orderFrontRegardless()
            }

            let isActiveDisplay = (slot.displayID == snapshot.activeDisplayID)
            let burstsForDisplay = snapshot.activeClickBursts.filter { $0.displayID == slot.displayID }

            if let arrow = snapshot.holdArrowGesture, arrow.isVisible {
                if slot.displayID == arrow.displayID {
                    slot.haloView.renderLiveArrow(
                        from: arrow.startLocalPoint,
                        to: arrow.endLocalPoint,
                        haloSettings: haloSettings
                    )
                } else {
                    slot.haloView.clearAll()
                }
                continue
            }

            if let gesture = snapshot.holdResizeGesture, gesture.isVisible {
                if slot.displayID == gesture.displayID {
                    slot.haloView.renderLiveResize(
                        rect: gesture.liveRect,
                        haloSettings: haloSettings
                    )
                } else {
                    slot.haloView.clearAll()
                }
                continue
            }

            let showHaloHere = snapshot.isHighlighterEnabled && snapshot.isHaloCurrentlyVisible && isActiveDisplay

            if snapshot.isHighlighterEnabled && (isActiveDisplay || !burstsForDisplay.isEmpty) {
                slot.haloView.render(
                    haloVisible: showHaloHere,
                    pointerPoint: isActiveDisplay ? snapshot.pointerLocalPoint : nil,
                    haloSettings: haloSettings,
                    clickBursts: burstsForDisplay,
                    now: now,
                    reducedMotion: reducedMotion
                )
            } else {
                slot.haloView.clearAll()
            }
        }
    }

    public func hideAllPanels() {
        for slot in slots.values {
            slot.haloView.clearAll()
            slot.panel.orderOut(nil)
        }
    }

    public func ensurePanelsVisibleForActiveSpace(anyOverlayEnabled: Bool) {
        guard anyOverlayEnabled else { return }
        for slot in slots.values {
            slot.panel.orderFrontRegardless()
        }
    }

    public static func displayID(for screen: NSScreen) -> CGDirectDisplayID {
        let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        return number.map { CGDirectDisplayID($0.uint32Value) } ?? CGMainDisplayID()
    }

    private func installDisplayObservers() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.reconcileDisplays()
            }
        }

        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.onSlotsChanged?()
            }
        }
    }
}

/// Root container inside `OverlayPanel` that ignores hits unless an active subview
/// (such as `AnnotationCanvasView` during Milestone 4 drawing) claims them.
@MainActor
private final class PassthroughContainerView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? {
        for subview in subviews.reversed() where !subview.isHidden {
            let local = convert(point, to: subview)
            if let hit = subview.hitTest(local) {
                return hit
            }
        }
        return nil
    }
}
