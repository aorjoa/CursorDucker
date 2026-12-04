import AppKit
import CursorDuckerCore

/// Interactive full-display vector annotation canvas supporting pen, highlighter, arrow,
/// rectangle, ellipse, inline text (with scroll-to-resize), Shift/Option modifiers,
/// selection/move/copy/paste/undo/redo, whiteboard background, and auto-erase.
@MainActor
public final class AnnotationCanvasView: NSView, NSTextFieldDelegate {
    public var isAnnotationActive: Bool = false {
        didSet {
            if !isAnnotationActive {
                commitInlineTextEditor()
                inProgressItem = nil
                marqueeRect = nil
            }
            needsDisplay = true
        }
    }

    public var isWhiteboardEnabled: Bool = false {
        didSet { needsDisplay = true }
    }

    public var document = AnnotationDocument()
    public var settings: AnnotationSettings = AnnotationSettings()

    public var onDocumentChanged: (() -> Void)?
    public var onSettingsUpdate: (((inout AnnotationSettings) -> Void) -> Void)?
    public var onRequestToggleWhiteboard: (() -> Void)?
    public var onRequestToggleShortcutHelp: (() -> Void)?
    public var onRequestExitAnnotation: (() -> Void)?
    public var onRequestCaptureScreenshot: ((Bool) -> Void)?
    public var onTextEditingStateChanged: ((Bool) -> Void)?

    private var dragStartPoint: CGPoint?
    private var lastDragPoint: CGPoint?
    private var isDraggingSelection: Bool = false
    private var didRecordSelectionMoveUndo: Bool = false
    private var freehandPoints: [CGPoint] = []
    private var inProgressItem: AnnotationItem?
    private var marqueeRect: CGRect?
    private var activeGradientPair: (RGBAColor, RGBAColor)?
    private var activeTextField: NSTextField?
    private var activeTextOrigin: CGPoint?

    private static let gradientPalette: [(RGBAColor, RGBAColor)] = [
        (.coral, .amber),
        (.sky, .violet),
        (.emerald, .sky),
        (.magenta, .coral),
        (.violet, .magenta)
    ]

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    public override var acceptsFirstResponder: Bool {
        isAnnotationActive
    }

    public override func hitTest(_ point: NSPoint) -> NSView? {
        guard isAnnotationActive else { return nil }
        return super.hitTest(point)
    }

    public override func draw(_ dirtyRect: NSRect) {
        guard isAnnotationActive || !document.items.isEmpty else { return }
        guard let context = NSGraphicsContext.current?.cgContext else { return }

        AnnotationRenderer.draw(
            items: document.items,
            inProgressItem: inProgressItem,
            selectedIDs: document.selectedIDs,
            marqueeRect: marqueeRect,
            whiteboardEnabled: isAnnotationActive && isWhiteboardEnabled,
            whiteboardColor: settings.whiteboardColor,
            in: context,
            bounds: bounds,
            now: Date.timeIntervalSinceReferenceDate,
            showSelectionChrome: isAnnotationActive
        )
    }

    // MARK: - Pointer & Tablet Input

    public override func mouseDown(with event: NSEvent) {
        guard isAnnotationActive else { return }
        commitInlineTextEditor()

        let point = convert(event.locationInWindow, from: nil)
        dragStartPoint = point
        lastDragPoint = point
        isDraggingSelection = false
        didRecordSelectionMoveUndo = false

        switch settings.activeTool {
        case .select:
            let additive = event.modifierFlags.contains(.shift)
            if let hitID = document.selectItem(at: point, additive: additive) {
                isDraggingSelection = document.selectedIDs.contains(hitID)
            } else {
                marqueeRect = CGRect(origin: point, size: .zero)
            }
            needsDisplay = true

        case .text:
            beginInlineTextEditor(at: point)

        case .pen, .highlighter:
            freehandPoints = [point]
            activeGradientPair = settings.useRandomGradient ? Self.gradientPalette.randomElement() : nil
            inProgressItem = buildFreehandItem(points: freehandPoints, modifiers: event.modifierFlags)
            needsDisplay = true

        case .arrow, .rectangle, .ellipse:
            activeGradientPair = settings.useRandomGradient ? Self.gradientPalette.randomElement() : nil
            inProgressItem = buildShapeItem(start: point, end: point, modifiers: event.modifierFlags)
            needsDisplay = true
        }
    }

    public override func mouseDragged(with event: NSEvent) {
        guard isAnnotationActive, let start = dragStartPoint else { return }
        let point = convert(event.locationInWindow, from: nil)

        switch settings.activeTool {
        case .select:
            if isDraggingSelection, let previous = lastDragPoint {
                let delta = CGSize(width: point.x - previous.x, height: point.y - previous.y)
                document.moveSelected(by: delta, recordUndo: !didRecordSelectionMoveUndo)
                didRecordSelectionMoveUndo = true
            } else {
                marqueeRect = CGRect(x: start.x, y: start.y, width: point.x - start.x, height: point.y - start.y)
            }
            lastDragPoint = point
            needsDisplay = true

        case .pen, .highlighter:
            let previousBox = inProgressItem?.boundingBox
            if event.modifierFlags.contains(.shift) {
                let snapped = ShapeConstraint.constrainedLineEnd(from: start, to: point, shiftPressed: true)
                freehandPoints = [start, snapped]
            } else if let last = freehandPoints.last {
                // Coalesce sub-1.5pt jitter so long strokes remain light & silky smooth
                if hypot(point.x - last.x, point.y - last.y) >= 1.5 {
                    freehandPoints.append(point)
                } else {
                    return
                }
            } else {
                freehandPoints.append(point)
            }
            inProgressItem = buildFreehandItem(points: freehandPoints, modifiers: event.modifierFlags)
            if let currentBox = inProgressItem?.boundingBox {
                let dirty = (previousBox?.union(currentBox) ?? currentBox).insetBy(dx: -24, dy: -24)
                setNeedsDisplay(dirty)
            } else {
                needsDisplay = true
            }

        case .arrow, .rectangle, .ellipse:
            let previousBox = inProgressItem?.boundingBox
            inProgressItem = buildShapeItem(start: start, end: point, modifiers: event.modifierFlags)
            if let currentBox = inProgressItem?.boundingBox {
                let dirty = (previousBox?.union(currentBox) ?? currentBox).insetBy(dx: -24, dy: -24)
                setNeedsDisplay(dirty)
            } else {
                needsDisplay = true
            }

        case .text:
            break
        }
    }

    public override func mouseUp(with event: NSEvent) {
        guard isAnnotationActive else { return }
        defer {
            dragStartPoint = nil
            lastDragPoint = nil
            isDraggingSelection = false
            didRecordSelectionMoveUndo = false
            freehandPoints.removeAll()
            inProgressItem = nil
            marqueeRect = nil
            needsDisplay = true
        }

        if settings.activeTool == .select {
            if let marquee = marqueeRect {
                document.selectItems(in: marquee, additive: event.modifierFlags.contains(.shift))
            }
            onDocumentChanged?()
            return
        }

        if var finalized = inProgressItem {
            let now = Date.timeIntervalSinceReferenceDate
            let invertAutoErase = event.modifierFlags.contains(.control)
            finalized.createdAt = now
            finalized.expiresAt = AnnotationDocument.expirationTimestamp(
                now: now,
                autoEraseEnabled: settings.autoEraseEnabled,
                invertAutoEraseModifier: invertAutoErase,
                delay: settings.autoEraseDelay
            )
            document.addItem(finalized)
            onDocumentChanged?()
        }
    }

    /// Scroll wheel over an existing text annotation resizes its font size live.
    public override func scrollWheel(with event: NSEvent) {
        guard isAnnotationActive else {
            super.scrollWheel(with: event)
            return
        }
        let point = convert(event.locationInWindow, from: nil)
        let delta = event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 0.25 : 2.0)
        if abs(delta) > 0.2, document.resizeText(at: point, deltaSize: delta) {
            needsDisplay = true
            onDocumentChanged?()
        }
    }

    // MARK: - Keyboard Shortcuts While Annotating

    public override func keyDown(with event: NSEvent) {
        guard isAnnotationActive else {
            super.keyDown(with: event)
            return
        }
        // Let inline text editor handle keys while typing
        if activeTextField != nil {
            super.keyDown(with: event)
            return
        }

        let chars = event.charactersIgnoringModifiers?.lowercased() ?? ""
        let flags = event.modifierFlags

        if event.keyCode == 53 { // Escape
            onRequestExitAnnotation?()
            return
        }

        if flags.contains(.command) {
            switch chars {
            case "z":
                if flags.contains(.shift) { document.redo() } else { document.undo() }
                needsDisplay = true
                onDocumentChanged?()
                return
            case "c":
                document.copySelected()
                return
            case "v":
                document.pasteClipboard(now: Date.timeIntervalSinceReferenceDate)
                needsDisplay = true
                onDocumentChanged?()
                return
            default:
                break
            }
        }

        if event.keyCode == 51 || event.keyCode == 117 { // Delete / Forward Delete
            document.deleteSelected()
            needsDisplay = true
            onDocumentChanged?()
            return
        }

        switch chars {
        case "v": onSettingsUpdate? { $0.activeTool = .select }
        case "p": onSettingsUpdate? { $0.activeTool = .pen }
        case "h": onSettingsUpdate? { $0.activeTool = .highlighter }
        case "a": onSettingsUpdate? { $0.activeTool = .arrow }
        case "r": onSettingsUpdate? { $0.activeTool = .rectangle }
        case "o": onSettingsUpdate? { $0.activeTool = .ellipse }
        case "t": onSettingsUpdate? { $0.activeTool = .text }
        case "1": onSettingsUpdate? { $0.selectedColorIndex = 0; $0.useRandomGradient = false }
        case "2": onSettingsUpdate? { $0.selectedColorIndex = 1; $0.useRandomGradient = false }
        case "3": onSettingsUpdate? { $0.selectedColorIndex = 2; $0.useRandomGradient = false }
        case "4": onSettingsUpdate? { $0.selectedColorIndex = 3; $0.useRandomGradient = false }
        case "5": onSettingsUpdate? { $0.selectedColorIndex = 4; $0.useRandomGradient = false }
        case "g": onSettingsUpdate? { $0.useRandomGradient.toggle() }
        case "[": onSettingsUpdate? { $0.lineWidth = AnnotationSettings.clampLineWidth($0.lineWidth - 2) }
        case "]": onSettingsUpdate? { $0.lineWidth = AnnotationSettings.clampLineWidth($0.lineWidth + 2) }
        case "e": onSettingsUpdate? { $0.autoEraseEnabled.toggle() }
        case "w": onRequestToggleWhiteboard?()
        case "c":
            document.clearAll()
            needsDisplay = true
            onDocumentChanged?()
        case "?", "/":
            onRequestToggleShortcutHelp?()
        default:
            super.keyDown(with: event)
        }
    }

    // MARK: - Inline Text Editor

    private func beginInlineTextEditor(at point: CGPoint) {
        commitInlineTextEditor()

        let field = NSTextField(frame: CGRect(x: point.x, y: point.y, width: 320, height: settings.textFontSize * 1.6))
        field.isBordered = true
        field.isBezeled = true
        field.drawsBackground = true
        field.backgroundColor = NSColor.windowBackgroundColor.withAlphaComponent(0.92)
        field.textColor = NSColor(cgColor: settings.currentColor.cgColor) ?? .labelColor
        field.font = NSFont(name: settings.textFontName, size: settings.textFontSize)
            ?? NSFont.systemFont(ofSize: settings.textFontSize, weight: .semibold)
        field.placeholderString = settings.showTextPlaceholder ? "Type annotation… (Return to place)" : ""
        field.delegate = self
        addSubview(field)

        activeTextField = field
        activeTextOrigin = point
        onTextEditingStateChanged?(true)
        window?.makeKey()
        window?.makeFirstResponder(field)
    }

    public func commitInlineTextEditor() {
        guard let field = activeTextField, let origin = activeTextOrigin else { return }
        let content = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        field.removeFromSuperview()
        activeTextField = nil
        activeTextOrigin = nil
        onTextEditingStateChanged?(false)

        if !content.isEmpty {
            let now = Date.timeIntervalSinceReferenceDate
            let item = AnnotationItem(
                geometry: .text(
                    origin: origin,
                    content: content,
                    fontName: settings.textFontName,
                    fontSize: settings.textFontSize
                ),
                color: settings.currentColor,
                lineWidth: settings.lineWidth,
                opacity: 1.0,
                createdAt: now,
                expiresAt: AnnotationDocument.expirationTimestamp(
                    now: now,
                    autoEraseEnabled: settings.autoEraseEnabled,
                    invertAutoEraseModifier: false,
                    delay: settings.autoEraseDelay
                )
            )
            document.addItem(item)
            needsDisplay = true
            onDocumentChanged?()
        }
    }

    public func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            commitInlineTextEditor()
            return true
        }
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            activeTextField?.stringValue = ""
            commitInlineTextEditor()
            return true
        }
        return false
    }

    // MARK: - Helpers

    private func buildFreehandItem(points: [CGPoint], modifiers: NSEvent.ModifierFlags) -> AnnotationItem {
        let isHighlighter = settings.activeTool == .highlighter
        let primary = activeGradientPair?.0 ?? settings.currentColor
        let secondary = activeGradientPair?.1
        return AnnotationItem(
            geometry: isHighlighter ? .highlighter(points: points) : .freehand(points: points),
            color: primary,
            secondaryGradientColor: secondary,
            lineWidth: settings.lineWidth,
            opacity: isHighlighter ? settings.highlighterOpacity : 1.0
        )
    }

    private func buildShapeItem(start: CGPoint, end: CGPoint, modifiers: NSEvent.ModifierFlags) -> AnnotationItem {
        let shift = modifiers.contains(.shift)
        let filled = modifiers.contains(.option)
        let primary = activeGradientPair?.0 ?? settings.currentColor
        let secondary = activeGradientPair?.1

        let geometry: AnnotationGeometry
        switch settings.activeTool {
        case .arrow:
            let snappedEnd = ShapeConstraint.constrainedLineEnd(from: start, to: end, shiftPressed: shift)
            geometry = .arrow(start: start, end: snappedEnd)
        case .rectangle:
            let rect = ShapeConstraint.constrainedRect(from: start, to: end, shiftPressed: shift)
            geometry = .rectangle(rect: rect, filled: filled)
        case .ellipse:
            let rect = ShapeConstraint.constrainedRect(from: start, to: end, shiftPressed: shift)
            geometry = .ellipse(rect: rect, filled: filled)
        default:
            geometry = .arrow(start: start, end: end)
        }

        return AnnotationItem(
            geometry: geometry,
            color: primary,
            secondaryGradientColor: secondary,
            lineWidth: settings.lineWidth,
            opacity: 1.0
        )
    }
}
