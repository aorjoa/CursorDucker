import AppKit
import CoreImage
import CoreMedia
import CursorDuckerCore
import IOSurface
import ScreenCaptureKit

/// Lightweight zero-copy frame wrapper holding a live `CVPixelBuffer` backed by an `IOSurface`.
/// CoreAnimation `CALayer.contents` renders `ioSurface` directly on the GPU without copying pixels.
public final class CapturedDisplayFrame: @unchecked Sendable {
    public let pixelBuffer: CVPixelBuffer
    public let pixelWidth: Int
    public let pixelHeight: Int

    public init(pixelBuffer: CVPixelBuffer) {
        self.pixelBuffer = pixelBuffer
        self.pixelWidth = CVPixelBufferGetWidth(pixelBuffer)
        self.pixelHeight = CVPixelBufferGetHeight(pixelBuffer)
    }

    public var ioSurface: AnyObject? {
        guard let unmanaged = CVPixelBufferGetIOSurface(pixelBuffer) else { return nil }
        return unmanaged.takeUnretainedValue()
    }
}

/// Streams live display frames via `ScreenCaptureKit`, excluding CursorDucker's own windows
/// so the magnification lens never captures itself recursively. Uses zero-copy `IOSurface` frames
/// during live streaming for locked 60/120 Hz magnification with minimal CPU/GPU overhead.
public final class ScreenCaptureService: NSObject, @unchecked Sendable {
    private let captureQueue = DispatchQueue(label: "com.cursorducker.screencapture", qos: .userInteractive)
    private let lock = NSLock()

    private var stream: SCStream?
    private var activeDisplayID: CGDirectDisplayID?
    private var frameHandler: (@Sendable (CGDirectDisplayID, CapturedDisplayFrame) -> Void)?

    public override init() {
        super.init()
    }

    public var isCapturing: Bool {
        lock.withLock { stream != nil }
    }

    public func startStreaming(
        displayID: CGDirectDisplayID,
        backingScale: CGFloat,
        onFrame: @escaping @Sendable (CGDirectDisplayID, CapturedDisplayFrame) -> Void
    ) async throws {
        await stopStreaming()

        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let scDisplay = content.displays.first(where: { $0.displayID == displayID }) ?? content.displays.first else {
            return
        }

        let currentPID = ProcessInfo.processInfo.processIdentifier
        let excludedApps = content.applications.filter { $0.processID == currentPID }
        let filter = SCContentFilter(
            display: scDisplay,
            excludingApplications: excludedApps,
            exceptingWindows: []
        )

        let config = SCStreamConfiguration()
        let effectiveScale = max(Int(backingScale.rounded()), 1)
        config.width = scDisplay.width * effectiveScale
        config.height = scDisplay.height * effectiveScale
        config.minimumFrameInterval = CMTime(value: 1, timescale: 60)
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.showsCursor = false
        config.queueDepth = 5

        let newStream = SCStream(filter: filter, configuration: config, delegate: nil)
        lock.withLock {
            self.activeDisplayID = scDisplay.displayID
            self.frameHandler = onFrame
            self.stream = newStream
        }

        try newStream.addStreamOutput(self, type: .screen, sampleHandlerQueue: captureQueue)
        try await newStream.startCapture()
    }

    public func stopStreaming() async {
        let existing: SCStream? = lock.withLock {
            let current = stream
            stream = nil
            activeDisplayID = nil
            frameHandler = nil
            return current
        }

        if let existing {
            try? await existing.stopCapture()
        }
    }

    /// Captures a single full-resolution screenshot of the given display excluding CursorDucker's overlays.
    public func captureSingleDisplayImage(displayID: CGDirectDisplayID, backingScale: CGFloat) async throws -> CGImage? {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let scDisplay = content.displays.first(where: { $0.displayID == displayID }) ?? content.displays.first else {
            return nil
        }

        let currentPID = ProcessInfo.processInfo.processIdentifier
        let excludedApps = content.applications.filter { $0.processID == currentPID }
        let filter = SCContentFilter(
            display: scDisplay,
            excludingApplications: excludedApps,
            exceptingWindows: []
        )

        let config = SCStreamConfiguration()
        let effectiveScale = max(Int(backingScale.rounded()), 1)
        config.width = scDisplay.width * effectiveScale
        config.height = scDisplay.height * effectiveScale
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.showsCursor = true

        if #available(macOS 14.0, *) {
            return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        } else {
            return try await captureFirstStreamFrame(filter: filter, config: config)
        }
    }

    private func captureFirstStreamFrame(filter: SCContentFilter, config: SCStreamConfiguration) async throws -> CGImage? {
        final class OneShotOutput: NSObject, SCStreamOutput, @unchecked Sendable {
            private let ciContext = CIContext(options: [.useSoftwareRenderer: false])
            private var continuation: CheckedContinuation<CGImage?, Never>?
            private let lock = NSLock()

            init(continuation: CheckedContinuation<CGImage?, Never>) {
                self.continuation = continuation
            }

            func finish(with image: CGImage?) {
                let cont: CheckedContinuation<CGImage?, Never>? = lock.withLock {
                    let current = continuation
                    continuation = nil
                    return current
                }
                cont?.resume(returning: image)
            }

            func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
                guard type == .screen, let pixelBuffer = sampleBuffer.imageBuffer else { return }
                let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
                let rect = CGRect(x: 0, y: 0, width: CVPixelBufferGetWidth(pixelBuffer), height: CVPixelBufferGetHeight(pixelBuffer))
                let cgImage = ciContext.createCGImage(ciImage, from: rect)
                finish(with: cgImage)
            }
        }

        let oneShotStream = SCStream(filter: filter, configuration: config, delegate: nil)
        let image: CGImage? = await withCheckedContinuation { continuation in
            let output = OneShotOutput(continuation: continuation)
            do {
                try oneShotStream.addStreamOutput(output, type: .screen, sampleHandlerQueue: captureQueue)
                oneShotStream.startCapture { error in
                    if error != nil {
                        output.finish(with: nil)
                    }
                }
            } catch {
                output.finish(with: nil)
            }
        }
        try? await oneShotStream.stopCapture()
        return image
    }
}

extension ScreenCaptureService: SCStreamOutput {
    public func stream(
        _ stream: SCStream,
        didOutputSampleBuffer sampleBuffer: CMSampleBuffer,
        of type: SCStreamOutputType
    ) {
        guard type == .screen, let pixelBuffer = sampleBuffer.imageBuffer else { return }

        let (displayID, handler) = lock.withLock { (activeDisplayID, frameHandler) }
        guard let displayID, let handler else { return }

        // Zero-copy pass-through of the IOSurface-backed CVPixelBuffer (no CIContext or CGImage copy!)
        handler(displayID, CapturedDisplayFrame(pixelBuffer: pixelBuffer))
    }
}
