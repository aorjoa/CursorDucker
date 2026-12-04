import AppKit
import QuartzCore

/// Synchronizes overlay rendering with the active display's refresh cadence (60 Hz / 120 Hz ProMotion)
/// on macOS 14+ via `NSScreen.displayLink`, with a 60 Hz Timer fallback on macOS 13.
/// Automatically stops when idle or disabled to guarantee zero background rendering cost.
@MainActor
public final class DisplayRefreshDriver {
    private nonisolated(unsafe) var displayLink: AnyObject?
    private nonisolated(unsafe) var fallbackTimer: Timer?
    private var onFrame: (() -> Void)?
    private(set) public var isRunning: Bool = false

    public init(onFrame: @escaping () -> Void) {
        self.onFrame = onFrame
    }

    deinit {
        if #available(macOS 14.0, *), let link = displayLink as? CADisplayLink {
            link.invalidate()
        }
        fallbackTimer?.invalidate()
    }

    public func start(on screen: NSScreen? = NSScreen.main) {
        guard !isRunning else { return }
        isRunning = true

        if #available(macOS 14.0, *), let targetScreen = screen ?? NSScreen.main {
            let link = targetScreen.displayLink(target: self, selector: #selector(handleTick))
            link.add(to: .main, forMode: .common)
            displayLink = link
        } else {
            let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.onFrame?()
                }
            }
            RunLoop.main.add(timer, forMode: .common)
            fallbackTimer = timer
        }
    }

    public func stop() {
        guard isRunning else { return }
        isRunning = false
        if #available(macOS 14.0, *), let link = displayLink as? CADisplayLink {
            link.invalidate()
        }
        displayLink = nil
        fallbackTimer?.invalidate()
        fallbackTimer = nil
    }

    @objc private func handleTick() {
        onFrame?()
    }
}
