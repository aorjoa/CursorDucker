import AppKit
import CursorDuckerCore

/// Composites annotated screens (whiteboard alone with zero permissions, or live display via
/// on-demand `ScreenCaptureKit` + vector marks) and saves to a security-scoped folder or copies to clipboard.
@MainActor
public final class ScreenshotExporter {
    private let captureService: ScreenCaptureService
    private let permissionManager: PermissionManager

    public init(captureService: ScreenCaptureService, permissionManager: PermissionManager) {
        self.captureService = captureService
        self.permissionManager = permissionManager
    }

    public func export(
        displayID: CGDirectDisplayID,
        displaySize: CGSize,
        backingScale: CGFloat,
        document: AnnotationDocument,
        whiteboardEnabled: Bool,
        whiteboardColor: RGBAColor,
        preferences: AppPreferences,
        copyToClipboard: Bool
    ) async -> String {
        let backgroundImage: CGImage?
        if whiteboardEnabled {
            backgroundImage = nil
        } else {
            guard permissionManager.ensureScreenRecordingPermission(featureName: "Annotated Screenshots") else {
                return "Screen Recording permission required for display screenshots."
            }
            backgroundImage = try? await captureService.captureSingleDisplayImage(
                displayID: displayID,
                backingScale: backingScale
            )
        }

        guard let composite = renderCompositeImage(
            background: backgroundImage,
            displaySize: displaySize,
            backingScale: backingScale,
            document: document,
            whiteboardEnabled: whiteboardEnabled,
            whiteboardColor: whiteboardColor
        ) else {
            return "Could not render annotated screenshot."
        }

        if copyToClipboard {
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.writeObjects([composite])
            return "Copied annotated screen to clipboard."
        } else {
            return savePNG(image: composite, preferences: preferences)
        }
    }

    private func renderCompositeImage(
        background: CGImage?,
        displaySize: CGSize,
        backingScale: CGFloat,
        document: AnnotationDocument,
        whiteboardEnabled: Bool,
        whiteboardColor: RGBAColor
    ) -> NSImage? {
        let pixelWidth = max(Int((displaySize.width * backingScale).rounded()), 1)
        let pixelHeight = max(Int((displaySize.height * backingScale).rounded()), 1)
        let colorSpace = CGColorSpaceCreateDeviceRGB()

        guard let ctx = CGContext(
            data: nil,
            width: pixelWidth,
            height: pixelHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        let bounds = CGRect(origin: .zero, size: displaySize)
        if let background {
            ctx.draw(background, in: CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight))
        }

        ctx.scaleBy(x: backingScale, y: backingScale)
        AnnotationRenderer.draw(
            items: document.items,
            inProgressItem: nil,
            selectedIDs: [],
            marqueeRect: nil,
            whiteboardEnabled: whiteboardEnabled,
            whiteboardColor: whiteboardColor,
            in: ctx,
            bounds: bounds,
            now: Date.timeIntervalSinceReferenceDate,
            showSelectionChrome: false
        )

        guard let finalCGImage = ctx.makeImage() else { return nil }
        return NSImage(cgImage: finalCGImage, size: displaySize)
    }

    private func savePNG(image: NSImage, preferences: AppPreferences) -> String {
        guard let tiffData = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData),
              let pngData = bitmap.representation(using: .png, properties: [:]) else {
            return "Failed to encode PNG."
        }

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        let filename = "CursorDucker-\(formatter.string(from: Date())).png"

        if let bookmark = preferences.screenshotFolderBookmark {
            var isStale = false
            if let folderURL = try? URL(
                resolvingBookmarkData: bookmark,
                options: .withSecurityScope,
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            ) {
                let accessed = folderURL.startAccessingSecurityScopedResource()
                defer { if accessed { folderURL.stopAccessingSecurityScopedResource() } }

                let targetURL = folderURL.appendingPathComponent(filename)
                do {
                    try pngData.write(to: targetURL)
                    return "Saved \(filename)"
                } catch {
                    // Fall through to save panel if bookmark folder is no longer writable
                }
            }
        }

        let savePanel = NSSavePanel()
        savePanel.allowedContentTypes = [.png]
        savePanel.nameFieldStringValue = filename
        NSApp.activate(ignoringOtherApps: true)
        if savePanel.runModal() == .OK, let url = savePanel.url {
            do {
                try pngData.write(to: url)
                return "Saved \(url.lastPathComponent)"
            } catch {
                return "Failed to save screenshot."
            }
        }
        return "Screenshot save cancelled."
    }
}
