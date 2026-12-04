import Carbon
import CursorDuckerCore
import Foundation

/// Zero-permission global & dynamic shortcut manager backed by Carbon HIToolbox
/// `RegisterEventHotKey`. Works inside App Sandbox without Accessibility or Input Monitoring.
@MainActor
public final class HotKeyManager {
    private static let signature: OSType = 0x4344_4B52 // 'CDKR'

    private nonisolated(unsafe) var eventHandlerRef: EventHandlerRef?
    private nonisolated(unsafe) var registeredRefs: [UInt32: EventHotKeyRef] = [:]
    private nonisolated(unsafe) var registeredIDs: [UInt32] = []
    private var idToAction: [UInt32: ShortcutAction] = [:]
    private static var nextGlobalID: UInt32 = 1
    public private(set) var lastRegistrationStatus: OSStatus = noErr
    private var onTrigger: ((ShortcutAction) -> Void)?

    /// Active handlers keyed by Carbon EventHotKeyID.id so multiple managers never clobber each other.
    private static var handlersByID: [UInt32: @MainActor () -> Void] = [:]
    private static var sharedHandlerInstalled = false

    public init(onTrigger: @escaping (ShortcutAction) -> Void) {
        self.onTrigger = onTrigger
        installHandlerIfNeeded()
    }

    deinit {
        for ref in registeredRefs.values {
            UnregisterEventHotKey(ref)
        }
        let idsToClear = registeredIDs
        Task { @MainActor in
            for id in idsToClear {
                HotKeyManager.handlersByID.removeValue(forKey: id)
            }
        }
    }

    /// Synchronizes registered system hotkeys with current settings and active-mode eligibility.
    /// Dynamic resize shortcuts are ONLY registered while `enableResizeShortcuts` is true,
    /// releasing them back to other apps the moment highlighting/spotlight/magnification stops.
    public func syncBindings(
        from shortcuts: ShortcutSettings,
        enableResizeShortcuts: Bool,
        enableZoomShortcuts: Bool
    ) {
        unregisterAll()

        for action in ShortcutAction.allCases {
            if action.isDynamicZoomShortcut && !enableZoomShortcuts {
                continue
            }
            if action.isDynamicResizeShortcut && !action.isDynamicZoomShortcut && !enableResizeShortcuts {
                continue
            }
            guard let binding = shortcuts.binding(for: action) else { continue }
            register(binding: binding, for: action)
        }
    }

    public var registeredActions: Set<ShortcutAction> {
        Set(idToAction.values)
    }

    public func unregisterAll() {
        for (id, ref) in registeredRefs {
            UnregisterEventHotKey(ref)
            Self.handlersByID.removeValue(forKey: id)
        }
        registeredRefs.removeAll()
        registeredIDs.removeAll()
        idToAction.removeAll()
    }

    private func register(binding: HotKeyBinding, for action: ShortcutAction) {
        let hotKeyIDNumber = Self.nextGlobalID
        Self.nextGlobalID &+= 1
        if Self.nextGlobalID == 0 { Self.nextGlobalID = 1 }

        let hotKeyID = EventHotKeyID(signature: Self.signature, id: hotKeyIDNumber)
        var hotKeyRef: EventHotKeyRef?
        let status = RegisterEventHotKey(
            binding.keyCode,
            Self.carbonModifiers(from: binding.modifiers),
            hotKeyID,
            GetEventDispatcherTarget(),
            0,
            &hotKeyRef
        )
        lastRegistrationStatus = status
        if status == noErr, let ref = hotKeyRef {
            registeredRefs[hotKeyIDNumber] = ref
            registeredIDs.append(hotKeyIDNumber)
            idToAction[hotKeyIDNumber] = action
            Self.handlersByID[hotKeyIDNumber] = { [weak self] in
                self?.onTrigger?(action)
            }
        }
    }

    private func installHandlerIfNeeded() {
        guard !Self.sharedHandlerInstalled else { return }
        Self.sharedHandlerInstalled = true
        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let callback: EventHandlerUPP = { _, event, _ in
            guard let event else { return OSStatus(eventNotHandledErr) }
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            guard status == noErr, hotKeyID.signature == HotKeyManager.signature else {
                return OSStatus(eventNotHandledErr)
            }
            let id = hotKeyID.id
            Task { @MainActor in
                HotKeyManager.handlersByID[id]?()
            }
            return noErr
        }
        InstallEventHandler(
            GetEventDispatcherTarget(),
            callback,
            1,
            &eventSpec,
            nil,
            &eventHandlerRef
        )
    }

    private static func carbonModifiers(from modifiers: KeyModifiers) -> UInt32 {
        var carbon: UInt32 = 0
        if modifiers.contains(.command) { carbon |= UInt32(cmdKey) }
        if modifiers.contains(.option) { carbon |= UInt32(optionKey) }
        if modifiers.contains(.control) { carbon |= UInt32(controlKey) }
        if modifiers.contains(.shift) { carbon |= UInt32(shiftKey) }
        return carbon
    }
}
