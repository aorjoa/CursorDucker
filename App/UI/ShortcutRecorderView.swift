import AppKit
import CursorDuckerCore
import SwiftUI

/// Native click-to-record keyboard shortcut control with clear button and modifier validation.
struct ShortcutRecorderView: View {
    let action: ShortcutAction
    let binding: HotKeyBinding?
    let hasConflict: Bool
    let onChange: (HotKeyBinding?) -> Void

    @State private var isRecording = false
    @State private var localMonitor: Any?

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(action.label)
                    .font(.body)
                if action.isDynamicResizeShortcut {
                    Text(action.isDynamicZoomShortcut
                         ? "Active only while Magnification is enabled"
                         : "Active only while Highlighter, Spotlight, or Magnification is enabled")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            if hasConflict {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .help("This shortcut conflicts with another CursorDucker action.")
            }

            Button {
                toggleRecording()
            } label: {
                Text(buttonTitle)
                    .font(.system(.body, design: .monospaced))
                    .frame(minWidth: 96)
            }
            .buttonStyle(.bordered)
            .tint(isRecording ? .accentColor : nil)

            Button {
                stopRecording()
                onChange(nil)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .disabled(binding == nil)
            .help("Clear shortcut")
        }
        .onDisappear {
            stopRecording()
        }
    }

    private var buttonTitle: String {
        if isRecording {
            return "Type keys…"
        }
        return binding?.displayString ?? "Not Set"
    }

    private func toggleRecording() {
        if isRecording {
            stopRecording()
        } else {
            startRecording()
        }
    }

    private func startRecording() {
        isRecording = true
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // Escape cancels recording
            if event.keyCode == 53 {
                stopRecording()
                return nil
            }
            let modifiers = Self.keyModifiers(from: event.modifierFlags)
            // Require at least one modifier for global hotkeys so normal typing isn't hijacked
            guard !modifiers.isEmpty else {
                NSSound.beep()
                return nil
            }
            let newBinding = HotKeyBinding(keyCode: UInt32(event.keyCode), modifiers: modifiers)
            stopRecording()
            onChange(newBinding)
            return nil
        }
    }

    private func stopRecording() {
        isRecording = false
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
            self.localMonitor = nil
        }
    }

    private static func keyModifiers(from flags: NSEvent.ModifierFlags) -> KeyModifiers {
        var result: KeyModifiers = []
        if flags.contains(.command) { result.insert(.command) }
        if flags.contains(.option) { result.insert(.option) }
        if flags.contains(.control) { result.insert(.control) }
        if flags.contains(.shift) { result.insert(.shift) }
        return result
    }
}
