import AppKit
import CursorDuckerCore

/// Coordinates `SpotlightOverlayView` instances across all connected display slots.
@MainActor
public final class SpotlightController {
    private unowned let coordinator: DisplayOverlayCoordinator

    public init(coordinator: DisplayOverlayCoordinator) {
        self.coordinator = coordinator
        for slot in coordinator.allSlots {
            attach(to: slot)
        }
    }

    public func attach(to slot: DisplayOverlayCoordinator.DisplayOverlaySlot) {
        guard slot.spotlightHostView == nil else { return }
        let view = SpotlightOverlayView(frame: slot.rootView.bounds)
        view.autoresizingMask = [.width, .height]
        // Place Spotlight at the bottom of the z-order so Halo & Annotations render cleanly above it.
        slot.rootView.addSubview(view, positioned: .below, relativeTo: slot.haloView)
        slot.spotlightHostView = view
    }

    public func render(snapshot: OverlayStateSnapshot, settings: SpotlightSettings) {
        for slot in coordinator.allSlots {
            attach(to: slot)
            guard let spotlightView = slot.spotlightHostView as? SpotlightOverlayView else { continue }
            let isActive = (slot.displayID == snapshot.activeDisplayID)
            spotlightView.render(
                enabled: snapshot.isSpotlightEnabled,
                isActiveDisplay: isActive,
                pointerPoint: isActive ? snapshot.pointerLocalPoint : nil,
                settings: settings
            )
        }
    }
}
