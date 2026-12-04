import AppKit
import CursorDuckerCore

/// Observes mouse movement and primary/secondary clicks across all apps using AppKit
/// global + local monitors. Does NOT require Accessibility, Input Monitoring, or
/// Screen Recording permissions, and executes synchronously on the main thread with zero Task hops.
@MainActor
public final class PointerEventMonitor {
    private nonisolated(unsafe) var globalMonitor: Any?
    private nonisolated(unsafe) var localMonitor: Any?
    private var currentMask: NSEvent.EventTypeMask = []

    public var onPointerMove: ((CGPoint) -> Void)?
    public var onClick: ((ClickKind, CGPoint) -> Void)?

    public init() {}

    deinit {
        if let globalMonitor {
            NSEvent.removeMonitor(globalMonitor)
        }
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
        }
    }

    public var isMonitoring: Bool {
        globalMonitor != nil || localMonitor != nil
    }

    public func updateMonitoring(trackMovement: Bool, trackClicks: Bool) {
        var mask: NSEvent.EventTypeMask = []
        if trackMovement {
            mask.formUnion([.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged])
        }
        if trackClicks {
            mask.formUnion([.leftMouseDown, .rightMouseDown])
        }

        guard mask != currentMask else { return }
        stop()
        currentMask = mask
        guard !mask.isEmpty else { return }

        // AppKit invokes global event monitor handlers on the main thread; avoid Task allocation overhead.
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
            let type = event.type
            let modifiers = event.modifierFlags
            let location = NSEvent.mouseLocation
            if Thread.isMainThread {
                MainActor.assumeIsolated {
                    self?.dispatch(type: type, modifierFlags: modifiers, globalLocation: location)
                }
            } else {
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        self?.dispatch(type: type, modifierFlags: modifiers, globalLocation: location)
                    }
                }
            }
        }

        localMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            let type = event.type
            let modifiers = event.modifierFlags
            let location = NSEvent.mouseLocation
            self?.dispatch(type: type, modifierFlags: modifiers, globalLocation: location)
            return event
        }
    }

    public func stop() {
        if let globalMonitor {
            NSEvent.removeMonitor(globalMonitor)
            self.globalMonitor = nil
        }
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
            self.localMonitor = nil
        }
        currentMask = []
    }

    private func dispatch(
        type: NSEvent.EventType,
        modifierFlags: NSEvent.ModifierFlags,
        globalLocation: CGPoint
    ) {
        switch type {
        case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
            onPointerMove?(globalLocation)
        case .leftMouseDown:
            let kind: ClickKind = modifierFlags.contains(.control) ? .secondary : .primary
            onClick?(kind, globalLocation)
        case .rightMouseDown:
            onClick?(.secondary, globalLocation)
        default:
            break
        }
    }
}
