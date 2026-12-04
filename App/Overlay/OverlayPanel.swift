import AppKit

/// Transparent, non-activating, click-through overlay panel that stays above full-screen apps
/// and desktop Spaces without stealing keyboard focus or intercepting normal mouse events.
@MainActor
public final class OverlayPanel: NSPanel {
    /// Only becomes true when the user is explicitly typing a text annotation in Milestone 4.
    public var allowsKeyFocusForTextAnnotation: Bool = false

    public init(contentRect: CGRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        level = .screenSaver
        collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .stationary,
            .ignoresCycle
        ]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        sharingType = .readOnly
        isMovable = false
        worksWhenModal = true
    }

    public override var canBecomeKey: Bool {
        allowsKeyFocusForTextAnnotation
    }

    public override var canBecomeMain: Bool {
        false
    }
}
