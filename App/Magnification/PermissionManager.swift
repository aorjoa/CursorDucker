import AppKit
import CoreGraphics

/// On-demand Screen Recording permission helper.
/// NEVER called at launch or during Highlighter, Spotlight, or Annotation drawing —
/// only consulted when the user explicitly activates Magnification or captures a display screenshot.
@MainActor
public final class PermissionManager {
    public private(set) var didRequestPermissionInSession: Bool = false

    public init() {}

    public func hasScreenRecordingPermission() -> Bool {
        CGPreflightScreenCaptureAccess()
    }

    /// Checks Screen Recording permission and, if denied, triggers the system prompt and offers
    /// a direct link to System Settings. Returns true if permission is currently granted.
    @discardableResult
    public func ensureScreenRecordingPermission(featureName: String) -> Bool {
        if CGPreflightScreenCaptureAccess() {
            return true
        }

        didRequestPermissionInSession = true
        let granted = CGRequestScreenCaptureAccess()
        if granted {
            return true
        }

        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = "Screen Recording Permission Required for \(featureName)"
        alert.informativeText = """
        CursorDucker needs Screen Recording permission only for \(featureName). \
        Pointer Highlighter, Spotlight, and Screen Drawing continue to work without it.

        After enabling CursorDucker in System Settings -> Privacy & Security -> Screen & System Audio Recording, \
        relaunch CursorDucker if macOS prompts you to.
        """
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Not Now")

        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                NSWorkspace.shared.open(url)
            }
        }
        return false
    }
}
