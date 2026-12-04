import AppKit

/// Detects press-and-hold of `⌘ + ⇧` (drag-to-highlight) and `Fn + ⌃` (live callout arrow)
/// globally across all apps inside App Sandbox with zero Accessibility or Input Monitoring permissions.
/// Combines `.flagsChanged` monitors with a lightweight `NSEvent.modifierFlags` poll so press and
/// release are caught even when stationary.
@MainActor
public final class ModifierGestureMonitor {
    private nonisolated(unsafe) var globalFlagsMonitor: Any?
    private nonisolated(unsafe) var localFlagsMonitor: Any?
    private nonisolated(unsafe) var pollTimer: Timer?

    public private(set) var isEnabled: Bool = false
    public private(set) var isCommandShiftHeld: Bool = false
    public private(set) var isFnControlHeld: Bool = false
    public var onCommandShiftChanged: ((Bool) -> Void)?
    public var onFnControlChanged: ((Bool) -> Void)?

    public init() {}

    deinit {
        if let globalFlagsMonitor { NSEvent.removeMonitor(globalFlagsMonitor) }
        if let localFlagsMonitor { NSEvent.removeMonitor(localFlagsMonitor) }
        pollTimer?.invalidate()
    }

    public func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        isEnabled = enabled
        if enabled {
            start()
        } else {
            stop()
        }
    }

    /// Evaluates current modifier flags immediately (can be called from mouse/VSync callbacks for 0 ms latency).
    public func evaluateFlags(_ rawFlags: NSEvent.ModifierFlags = NSEvent.modifierFlags) {
        guard isEnabled else { return }

        let matchedCmdShift = Self.isPureCommandShift(rawFlags)
        if matchedCmdShift != isCommandShiftHeld {
            isCommandShiftHeld = matchedCmdShift
            onCommandShiftChanged?(matchedCmdShift)
        }

        let matchedFnControl = Self.isPureFnControl(rawFlags)
        if matchedFnControl != isFnControlHeld {
            isFnControlHeld = matchedFnControl
            onFnControlChanged?(matchedFnControl)
        }
    }

    public static func isPureCommandShift(_ flags: NSEvent.ModifierFlags) -> Bool {
        let relevant = flags.intersection([.command, .shift, .option, .control])
        return relevant == [.command, .shift]
    }

    public static func isPureFnControl(_ flags: NSEvent.ModifierFlags) -> Bool {
        let relevant = flags.intersection([.function, .control, .command, .option, .shift])
        return relevant == [.function, .control]
    }

    private func start() {
        stopMonitorsOnly()

        globalFlagsMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            let flags = event.modifierFlags
            if Thread.isMainThread {
                MainActor.assumeIsolated { self?.evaluateFlags(flags) }
            } else {
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self?.evaluateFlags(flags) }
                }
            }
        }

        localFlagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.evaluateFlags(event.modifierFlags)
            return event
        }

        // Lightweight atomic read of NSEvent.modifierFlags works without Accessibility permission.
        let timer = Timer(timeInterval: 0.04, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.evaluateFlags(NSEvent.modifierFlags)
            }
        }
        timer.tolerance = 0.015
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
    }

    private func stop() {
        stopMonitorsOnly()
        if isCommandShiftHeld {
            isCommandShiftHeld = false
            onCommandShiftChanged?(false)
        }
        if isFnControlHeld {
            isFnControlHeld = false
            onFnControlChanged?(false)
        }
    }

    private func stopMonitorsOnly() {
        if let globalFlagsMonitor {
            NSEvent.removeMonitor(globalFlagsMonitor)
            self.globalFlagsMonitor = nil
        }
        if let localFlagsMonitor {
            NSEvent.removeMonitor(localFlagsMonitor)
            self.localFlagsMonitor = nil
        }
        pollTimer?.invalidate()
        pollTimer = nil
    }
}
