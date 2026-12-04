import Foundation

public struct KeyModifiers: OptionSet, Codable, Equatable, Hashable, Sendable {
    public let rawValue: UInt32

    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    public static let command = KeyModifiers(rawValue: 1 << 0)
    public static let option = KeyModifiers(rawValue: 1 << 1)
    public static let control = KeyModifiers(rawValue: 1 << 2)
    public static let shift = KeyModifiers(rawValue: 1 << 3)

    public var displaySymbols: String {
        var result = ""
        if contains(.control) { result += "⌃" }
        if contains(.option) { result += "⌥" }
        if contains(.shift) { result += "⇧" }
        if contains(.command) { result += "⌘" }
        return result
    }
}

public struct HotKeyBinding: Codable, Equatable, Hashable, Sendable {
    /// Carbon virtual key code (kVK_*).
    public var keyCode: UInt32
    public var modifiers: KeyModifiers

    public init(keyCode: UInt32, modifiers: KeyModifiers) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    public var displayString: String {
        "\(modifiers.displaySymbols)\(Self.keyDisplayName(for: keyCode))"
    }

    public static func keyDisplayName(for keyCode: UInt32) -> String {
        switch keyCode {
        case 0: return "A"
        case 1: return "S"
        case 2: return "D"
        case 3: return "F"
        case 4: return "H"
        case 5: return "G"
        case 6: return "Z"
        case 7: return "X"
        case 8: return "C"
        case 9: return "V"
        case 11: return "B"
        case 12: return "Q"
        case 13: return "W"
        case 14: return "E"
        case 15: return "R"
        case 16: return "Y"
        case 17: return "T"
        case 18: return "1"
        case 19: return "2"
        case 20: return "3"
        case 21: return "4"
        case 22: return "6"
        case 23: return "5"
        case 24: return "="
        case 25: return "9"
        case 26: return "7"
        case 27: return "-"
        case 28: return "8"
        case 29: return "0"
        case 30: return "]"
        case 31: return "O"
        case 32: return "U"
        case 33: return "["
        case 34: return "I"
        case 35: return "P"
        case 36: return "↩"
        case 37: return "L"
        case 38: return "J"
        case 39: return "'"
        case 40: return "K"
        case 41: return ";"
        case 42: return "\\"
        case 43: return ","
        case 44: return "/"
        case 45: return "N"
        case 46: return "M"
        case 47: return "."
        case 48: return "⇥"
        case 49: return "Space"
        case 50: return "`"
        case 51: return "⌫"
        case 53: return "⎋"
        case 123: return "←"
        case 124: return "→"
        case 125: return "↓"
        case 126: return "↑"
        default: return "Key(\(keyCode))"
        }
    }
}

public enum ShortcutAction: String, Codable, CaseIterable, Identifiable, Sendable {
    case toggleHighlighter
    case toggleSpotlight
    case toggleMagnification
    case toggleAnnotation
    case toggleWhiteboard
    case captureScreenshot
    case copyScreenshot
    case increaseSize
    case decreaseSize
    case increaseZoom
    case decreaseZoom

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .toggleHighlighter: return "Toggle Pointer Highlighter"
        case .toggleSpotlight: return "Toggle Spotlight"
        case .toggleMagnification: return "Toggle Magnification"
        case .toggleAnnotation: return "Toggle Screen Annotation"
        case .toggleWhiteboard: return "Toggle Whiteboard"
        case .captureScreenshot: return "Save Annotated Screenshot"
        case .copyScreenshot: return "Copy Annotated Screenshot"
        case .increaseSize: return "Increase Halo / Spotlight / Lens Size"
        case .decreaseSize: return "Decrease Halo / Spotlight / Lens Size"
        case .increaseZoom: return "Increase Magnification Zoom"
        case .decreaseZoom: return "Decrease Magnification Zoom"
        }
    }

    /// Resize and zoom shortcuts are dynamically registered only when an eligible mode is active.
    public var isDynamicResizeShortcut: Bool {
        switch self {
        case .increaseSize, .decreaseSize, .increaseZoom, .decreaseZoom:
            return true
        case .toggleHighlighter, .toggleSpotlight, .toggleMagnification,
             .toggleAnnotation, .toggleWhiteboard, .captureScreenshot, .copyScreenshot:
            return false
        }
    }

    public var isDynamicZoomShortcut: Bool {
        self == .increaseZoom || self == .decreaseZoom
    }
}

public struct ShortcutConflict: Equatable, Hashable, Identifiable, Sendable {
    public let binding: HotKeyBinding
    public let actions: [ShortcutAction]

    public var id: String {
        "\(binding.keyCode)-\(binding.modifiers.rawValue)-\(actions.map(\.rawValue).joined(separator: ","))"
    }

    public init(binding: HotKeyBinding, actions: [ShortcutAction]) {
        self.binding = binding
        self.actions = actions
    }
}
