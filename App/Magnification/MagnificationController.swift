import AppKit
import CursorDuckerCore

/// Coordinates on-demand Screen Recording permission, `ScreenCaptureService`, and per-display
/// `MagnifierOverlayView` layers. Tears down capture immediately when Magnification turns off.
@MainActor
public final class MagnificationController {
    private unowned let coordinator: DisplayOverlayCoordinator
    public let permissionManager: PermissionManager
    public let captureService: ScreenCaptureService

    private var streamingDisplayID: CGDirectDisplayID?
    private var latestFrames: [CGDirectDisplayID: CapturedDisplayFrame] = [:]
    private var streamTask: Task<Void, Never>?

    public var onPermissionDenied: (() -> Void)?

    public init(
        coordinator: DisplayOverlayCoordinator,
        permissionManager: PermissionManager = PermissionManager(),
        captureService: ScreenCaptureService = ScreenCaptureService()
    ) {
        self.coordinator = coordinator
        self.permissionManager = permissionManager
        self.captureService = captureService

        for slot in coordinator.allSlots {
            attach(to: slot)
        }
    }

    public func attach(to slot: DisplayOverlayCoordinator.DisplayOverlaySlot) {
        guard slot.magnifierHostView == nil else { return }
        let view = MagnifierOverlayView(frame: slot.rootView.bounds)
        view.autoresizingMask = [.width, .height]
        slot.rootView.addSubview(view, positioned: .below, relativeTo: slot.haloView)
        slot.magnifierHostView = view
    }

    public func setEnabled(_ enabled: Bool, activeDisplayID: CGDirectDisplayID?) {
        if !enabled {
            stopCapture()
            clearAllViews()
            return
        }

        // Only check/request Screen Recording permission when Magnification is explicitly turned on.
        guard permissionManager.ensureScreenRecordingPermission(featureName: "Magnification") else {
            onPermissionDenied?()
            return
        }

        if let targetID = activeDisplayID ?? coordinator.allSlots.first?.displayID {
            ensureStreaming(displayID: targetID)
        }
    }

    public func render(snapshot: OverlayStateSnapshot, settings: MagnificationSettings) {
        guard snapshot.isMagnificationEnabled else {
            if streamingDisplayID != nil {
                stopCapture()
            }
            clearAllViews()
            return
        }

        if let activeID = snapshot.activeDisplayID, activeID != streamingDisplayID {
            ensureStreaming(displayID: activeID)
        }

        for slot in coordinator.allSlots {
            attach(to: slot)
            guard let magView = slot.magnifierHostView as? MagnifierOverlayView else { continue }
            let isActive = (slot.displayID == snapshot.activeDisplayID)
            if isActive {
                magView.render(
                    enabled: true,
                    pointerPoint: snapshot.pointerLocalPoint,
                    capturedFrame: latestFrames[slot.displayID],
                    settings: settings
                )
            } else {
                magView.clear()
            }
        }
    }

    public func stopCapture() {
        streamTask?.cancel()
        streamTask = nil
        streamingDisplayID = nil
        latestFrames.removeAll()
        let service = captureService
        Task {
            await service.stopStreaming()
        }
    }

    private func ensureStreaming(displayID: CGDirectDisplayID) {
        guard streamingDisplayID != displayID else { return }
        streamingDisplayID = displayID
        streamTask?.cancel()

        let scale = coordinator.slot(for: displayID)?.descriptor.backingScaleFactor ?? 2.0
        let service = captureService
        streamTask = Task { [weak self] in
            do {
                try await service.startStreaming(displayID: displayID, backingScale: scale) { [weak self] id, frame in
                    Task { @MainActor [weak self] in
                        self?.latestFrames[id] = frame
                    }
                }
            } catch {
                await MainActor.run { [weak self] in
                    self?.streamingDisplayID = nil
                }
            }
        }
    }

    private func clearAllViews() {
        for slot in coordinator.allSlots {
            (slot.magnifierHostView as? MagnifierOverlayView)?.clear()
        }
    }
}
