import AppKit
import CursorDuckerCore
import SwiftUI

/// Draggable, hideable floating HUD tool palette, compact current-tool indicator,
/// and in-session shortcut cheat-sheet overlay for Screen Annotation.
@MainActor
public final class AnnotationHUDController {
    private var palettePanel: NSPanel?
    private var toolBadgePanel: NSPanel?
    private var shortcutHelpPanel: NSPanel?

    public var isPaletteHidden: Bool = false
    public var isShortcutHelpVisible: Bool = false

    private let appController: AppController
    private var onUndo: () -> Void
    private var onRedo: () -> Void
    private var onClear: () -> Void
    private var onSaveScreenshot: () -> Void
    private var onCopyScreenshot: () -> Void
    private var onDone: () -> Void

    public init(
        appController: AppController,
        onUndo: @escaping () -> Void,
        onRedo: @escaping () -> Void,
        onClear: @escaping () -> Void,
        onSaveScreenshot: @escaping () -> Void,
        onCopyScreenshot: @escaping () -> Void,
        onDone: @escaping () -> Void
    ) {
        self.appController = appController
        self.onUndo = onUndo
        self.onRedo = onRedo
        self.onClear = onClear
        self.onSaveScreenshot = onSaveScreenshot
        self.onCopyScreenshot = onCopyScreenshot
        self.onDone = onDone
    }

    public func show(on screen: NSScreen, startHidden: Bool) {
        isPaletteHidden = startHidden
        updatePanels(on: screen)
    }

    public func hideAll() {
        palettePanel?.orderOut(nil)
        toolBadgePanel?.orderOut(nil)
        shortcutHelpPanel?.orderOut(nil)
        isShortcutHelpVisible = false
    }

    public func togglePaletteVisibility(on screen: NSScreen?) {
        isPaletteHidden.toggle()
        if let screen = screen ?? NSScreen.main {
            updatePanels(on: screen)
        }
    }

    public func toggleShortcutHelp(on screen: NSScreen?) {
        isShortcutHelpVisible.toggle()
        if isShortcutHelpVisible, let screen = screen ?? NSScreen.main {
            showShortcutHelp(on: screen)
        } else {
            shortcutHelpPanel?.orderOut(nil)
        }
    }

    public func refreshToolBadge(on screen: NSScreen?) {
        guard let screen = screen ?? NSScreen.main else { return }
        updateToolBadge(on: screen)
    }

    private func updatePanels(on screen: NSScreen) {
        if isPaletteHidden {
            palettePanel?.orderOut(nil)
        } else {
            showPalette(on: screen)
        }
        updateToolBadge(on: screen)
    }

    private func showPalette(on screen: NSScreen) {
        let panel: NSPanel
        if let existing = palettePanel {
            panel = existing
        } else {
            let newPanel = NSPanel(
                contentRect: CGRect(x: 0, y: 0, width: 760, height: 54),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            newPanel.isOpaque = false
            newPanel.backgroundColor = .clear
            newPanel.hasShadow = true
            newPanel.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
            newPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            newPanel.isMovableByWindowBackground = true
            newPanel.hidesOnDeactivate = false

            let view = AnnotationPaletteView(
                controller: appController,
                onUndo: onUndo,
                onRedo: onRedo,
                onClear: onClear,
                onSaveScreenshot: onSaveScreenshot,
                onCopyScreenshot: onCopyScreenshot,
                onToggleHelp: { [weak self] in self?.toggleShortcutHelp(on: screen) },
                onHidePalette: { [weak self] in self?.togglePaletteVisibility(on: screen) },
                onDone: onDone
            )
            newPanel.contentViewController = NSHostingController(rootView: view)

            let origin = CGPoint(
                x: screen.frame.midX - 345,
                y: screen.visibleFrame.minY + 28
            )
            newPanel.setFrameOrigin(origin)
            palettePanel = newPanel
            panel = newPanel
        }
        panel.orderFrontRegardless()
    }

    private func updateToolBadge(on screen: NSScreen) {
        guard appController.settings.annotation.showCurrentToolIndicator else {
            toolBadgePanel?.orderOut(nil)
            return
        }

        let panel: NSPanel
        if let existing = toolBadgePanel {
            panel = existing
        } else {
            let newPanel = NSPanel(
                contentRect: CGRect(x: 0, y: 0, width: 265, height: 34),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            newPanel.isOpaque = false
            newPanel.backgroundColor = .clear
            newPanel.hasShadow = true
            newPanel.ignoresMouseEvents = true
            newPanel.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
            newPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            newPanel.hidesOnDeactivate = false
            newPanel.contentViewController = NSHostingController(
                rootView: CurrentToolIndicatorView(controller: appController)
            )
            toolBadgePanel = newPanel
            panel = newPanel
        }

        let origin = CGPoint(
            x: screen.visibleFrame.maxX - 280,
            y: screen.visibleFrame.maxY - 48
        )
        panel.setFrameOrigin(origin)
        panel.orderFrontRegardless()
    }

    private func showShortcutHelp(on screen: NSScreen) {
        let panel: NSPanel
        if let existing = shortcutHelpPanel {
            panel = existing
        } else {
            let newPanel = NSPanel(
                contentRect: CGRect(x: 0, y: 0, width: 420, height: 360),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            newPanel.isOpaque = false
            newPanel.backgroundColor = .clear
            newPanel.hasShadow = true
            newPanel.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 2)
            newPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            newPanel.isMovableByWindowBackground = true
            newPanel.contentViewController = NSHostingController(
                rootView: ShortcutHelpOverlayView(onClose: { [weak self] in
                    self?.isShortcutHelpVisible = false
                    self?.shortcutHelpPanel?.orderOut(nil)
                })
            )
            shortcutHelpPanel = newPanel
            panel = newPanel
        }

        let origin = CGPoint(
            x: screen.frame.midX - 210,
            y: screen.frame.midY - 180
        )
        panel.setFrameOrigin(origin)
        panel.orderFrontRegardless()
    }
}

private struct AnnotationPaletteView: View {
    @ObservedObject var controller: AppController
    let onUndo: () -> Void
    let onRedo: () -> Void
    let onClear: () -> Void
    let onSaveScreenshot: () -> Void
    let onCopyScreenshot: () -> Void
    let onToggleHelp: () -> Void
    let onHidePalette: () -> Void
    let onDone: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            // Drawing Tools
            ForEach(AnnotationTool.allCases) { tool in
                Button {
                    controller.updateSettings { $0.annotation.activeTool = tool }
                } label: {
                    Image(systemName: iconName(for: tool))
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .background(
                    controller.settings.annotation.activeTool == tool
                        ? Color.accentColor.opacity(0.25)
                        : Color.clear
                )
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .help("\(tool.displayName) (\(tool.shortcutHint))")
            }

            Divider().frame(height: 24)

            // 5 Favorite Color Swatches + Gradient Toggle
            ForEach(0..<5, id: \.self) { idx in
                let color = controller.settings.annotation.favoriteColors[idx]
                Button {
                    controller.updateSettings {
                        $0.annotation.selectedColorIndex = idx
                        $0.annotation.useRandomGradient = false
                    }
                } label: {
                    Circle()
                        .fill(color.swiftUIColor)
                        .frame(width: 16, height: 16)
                        .overlay(
                            Circle().strokeBorder(
                                !controller.settings.annotation.useRandomGradient &&
                                controller.settings.annotation.selectedColorIndex == idx
                                    ? Color.primary
                                    : Color.clear,
                                lineWidth: 2
                            )
                        )
                }
                .buttonStyle(.plain)
                .help("Favorite Color \(idx + 1)")
            }

            Button {
                controller.updateSettings { $0.annotation.useRandomGradient.toggle() }
            } label: {
                Image(systemName: "sparkles")
                    .foregroundStyle(controller.settings.annotation.useRandomGradient ? Color.accentColor : Color.secondary)
            }
            .buttonStyle(.plain)
            .help("Random Gradient (G)")

            Divider().frame(height: 24)

            // Thickness, Whiteboard, Auto-erase
            Button {
                controller.updateSettings {
                    $0.annotation.lineWidth = AnnotationSettings.clampLineWidth($0.annotation.lineWidth - 2)
                }
            } label: {
                Image(systemName: "minus.circle")
            }
            .buttonStyle(.plain)
            .help("Decrease Thickness ([)")

            Text("\(Int(controller.settings.annotation.lineWidth))")
                .font(.caption.monospacedDigit())
                .frame(width: 20)

            Button {
                controller.updateSettings {
                    $0.annotation.lineWidth = AnnotationSettings.clampLineWidth($0.annotation.lineWidth + 2)
                }
            } label: {
                Image(systemName: "plus.circle")
            }
            .buttonStyle(.plain)
            .help("Increase Thickness (])")

            Button {
                controller.toggleWhiteboard()
            } label: {
                Image(systemName: "rectangle.on.rectangle")
                    .foregroundStyle(controller.isWhiteboardEnabled ? Color.accentColor : Color.secondary)
            }
            .buttonStyle(.plain)
            .help("Whiteboard (W)")

            Button {
                controller.updateSettings { $0.annotation.touchDrawEnabled.toggle() }
            } label: {
                Image(systemName: "hand.draw")
                    .foregroundStyle(controller.settings.annotation.touchDrawEnabled ? Color.accentColor : Color.secondary)
            }
            .buttonStyle(.plain)
            .help("Trackpad Touch Draw — draw with 1 finger without clicking")

            Button {
                controller.updateSettings {
                    $0.annotation.touchDrawEnabled = true
                    $0.annotation.trackpadDrawMode = $0.annotation.trackpadDrawMode == .cursorGlide
                        ? .tabletSurface
                        : .cursorGlide
                }
            } label: {
                Image(systemName: controller.settings.annotation.trackpadDrawMode == .tabletSurface
                      ? "rectangle.dashed"
                      : "cursorarrow.motionlines")
                    .foregroundStyle(
                        controller.settings.annotation.touchDrawEnabled &&
                        controller.settings.annotation.trackpadDrawMode == .tabletSurface
                            ? Color.accentColor
                            : Color.secondary
                    )
            }
            .buttonStyle(.plain)
            .help("Switch Trackpad Mode (M): Glide at Cursor vs. Trackpad Tablet Area")

            Button {
                controller.updateSettings { $0.annotation.autoEraseEnabled.toggle() }
            } label: {
                Image(systemName: "timer")
                    .foregroundStyle(controller.settings.annotation.autoEraseEnabled ? Color.accentColor : Color.secondary)
            }
            .buttonStyle(.plain)
            .help("Auto-Erase (E)")

            Divider().frame(height: 24)

            // Undo, Redo, Clear, Screenshot, Help, Done
            Button(action: onUndo) { Image(systemName: "arrow.uturn.backward") }
                .buttonStyle(.plain).help("Undo (⌘Z)")
            Button(action: onRedo) { Image(systemName: "arrow.uturn.forward") }
                .buttonStyle(.plain).help("Redo (⌘⇧Z)")
            Button(action: onClear) { Image(systemName: "trash") }
                .buttonStyle(.plain).help("Clear All (C)")
            Button(action: onCopyScreenshot) { Image(systemName: "doc.on.doc") }
                .buttonStyle(.plain).help("Copy Annotated Screen")
            Button(action: onSaveScreenshot) { Image(systemName: "camera") }
                .buttonStyle(.plain).help("Save Annotated Screen")
            Button(action: onToggleHelp) { Image(systemName: "questionmark.circle") }
                .buttonStyle(.plain).help("Shortcut Help (?)")
            Button(action: onHidePalette) { Image(systemName: "eye.slash") }
                .buttonStyle(.plain).help("Hide Palette")

            Button("Done", action: onDone)
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
        .clipShape(Capsule())
        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.15), lineWidth: 1))
    }

    private func iconName(for tool: AnnotationTool) -> String {
        switch tool {
        case .select: return "cursorarrow"
        case .pen: return "pencil"
        case .highlighter: return "highlighter"
        case .arrow: return "arrow.up.right"
        case .rectangle: return "rectangle"
        case .ellipse: return "circle"
        case .text: return "textformat"
        }
    }
}

private struct CurrentToolIndicatorView: View {
    @ObservedObject var controller: AppController

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(controller.settings.annotation.currentColor.swiftUIColor)
                .frame(width: 10, height: 10)
            Text(controller.settings.annotation.activeTool.displayName)
                .font(.caption.bold())
            if controller.settings.annotation.touchDrawEnabled {
                let hint = controller.settings.annotation.trackpadDrawMode == .tabletSurface
                    ? "• Tablet Area (Space: Move)"
                    : "• Touch Draw (Space: Move)"
                Text(hint)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else if controller.settings.annotation.interactiveMode {
                Text("• Hold Fn to Draw")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                Text("• Hold Fn to Click App")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.ultraThinMaterial)
        .clipShape(Capsule())
        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.15), lineWidth: 1))
    }
}

private struct ShortcutHelpOverlayView: View {
    let onClose: () -> Void

    private let entries: [(String, String)] = [
        ("V / P / H / A / R / O / T", "Select, Pen, Highlighter, Arrow, Rect, Ellipse, Text"),
        ("M / Hold Space", "Switch Tablet Area / Move without inking"),
        ("1 – 5 / G", "Favorite Colors / Toggle Random Gradient"),
        ("Shift + Drag", "Straight line, perfect square, or perfect circle"),
        ("Option + Drag", "Fill rectangle or ellipse with translucent color"),
        ("Hold Fn", "Pass clicks to underlying app (inverted in Interactive Mode)"),
        ("Control + Draw", "Temporarily reverse Auto-Erase for this stroke"),
        ("Scroll over Text", "Resize text annotation live"),
        ("[ / ]", "Decrease / Increase line thickness"),
        ("⌘Z / ⌘⇧Z / ⌘C / ⌘V / ⌫", "Undo, Redo, Copy, Paste, Delete selected"),
        ("W / E / C / ? / Esc", "Whiteboard, Auto-Erase, Clear, Help, Exit")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Annotation Shortcuts", systemImage: "keyboard")
                    .font(.headline)
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Divider()

            ForEach(entries, id: \.0) { keys, desc in
                HStack(alignment: .top) {
                    Text(keys)
                        .font(.caption.monospaced().bold())
                        .frame(width: 165, alignment: .leading)
                    Text(desc)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(16)
        .frame(width: 420)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.16), lineWidth: 1)
        )
    }
}
