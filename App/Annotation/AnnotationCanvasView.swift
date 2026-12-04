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
                cancelInProgressStroke()
                isTouchDrawing = false
                suppressTouchUntilAllLifted = false
                isSpaceHeldToGlide = false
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

    // Trackpad NSTouch (clickless direct drawing) state
    private var isTouchDrawing: Bool = false
    private var touchStrokeStartedAt: TimeInterval = 0
    private var touchMaxTravel: CGFloat = 0
    private var suppressTouchUntilAllLifted: Bool = false
    private var isSpaceHeldToGlide: Bool = false
    private var tabletPadCenter: CGPoint?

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
        allowedTouchTypes = [.indirect]
        wantsRestingTouches = false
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

        if isAnnotationActive && settings.touchDrawEnabled && settings.trackpadDrawMode == .tabletSurface {
            drawTabletPadGuide(in: context)
        }
    }

    private var activeTabletPadRect: CGRect {
        ShapeConstraint.tabletRegionRect(
            in: bounds,
            center: tabletPadCenter,
            scale: CGFloat(settings.tabletRegionScale)
        )
    }

    private func drawTabletPadGuide(in context: CGContext) {
        let padRect = activeTabletPadRect
        let path = CGPath(roundedRect: padRect, cornerWidth: 14, cornerHeight: 14, transform: nil)

        context.saveGState()
        defer { context.restoreGState() }

        // Subtle tinted interior wash + crisp dashed border (never included in exported screenshots)
        context.setFillColor(NSColor.controlAccentColor.withAlphaComponent(isSpaceHeldToGlide ? 0.10 : 0.045).cgColor)
        context.addPath(path)
        context.fillPath()

        context.setStrokeColor(NSColor.controlAccentColor.withAlphaComponent(isSpaceHeldToGlide ? 0.85 : 0.55).cgColor)
        context.setLineWidth(isSpaceHeldToGlide ? 2.0 : 1.5)
        context.setLineDash(phase: 0, lengths: [8, 6])
        context.addPath(path)
        context.strokePath()

        // Compact corner label inside the top-left of the pad
        let label = isSpaceHeldToGlide
            ? "Moving Trackpad Area…"
            : "Trackpad Area (\(Int(settings.tabletRegionScale * 100))%) • Hold Space to move"
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
            .foregroundColor: NSColor.controlAccentColor.withAlphaComponent(0.9)
        ]
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        NSAttributedString(string: label, attributes: attrs)
            .draw(at: CGPoint(x: padRect.minX + 12, y: padRect.maxY - 22))
        NSGraphicsContext.restoreGraphicsState()
    }

    // MARK: - Trackpad Direct Touch Drawing (No Click Required)

    public override func touchesBegan(with event: NSEvent) {
        guard isAnnotationActive, settings.touchDrawEnabled, activeTextField == nil else {
            super.touchesBegan(with: event)
            return
        }
        guard settings.activeTool != .select, settings.activeTool != .text else {
            super.touchesBegan(with: event)
            return
        }

        let touching = event.touches(matching: .touching, in: self)
        if touching.count >= 2 {
            handleMultiTouchInterruption(modifiers: event.modifierFlags)
            return
        }

        guard !suppressTouchUntilAllLifted, !isSpaceHeldToGlide, let touch = touching.first else {
            return
        }

        let point = canvasPoint(for: touch, event: event)
        isTouchDrawing = true
        touchStrokeStartedAt = Date.timeIntervalSinceReferenceDate
        touchMaxTravel = 0
        beginDrawingStroke(at: point, modifiers: event.modifierFlags)
    }

    public override func touchesMoved(with event: NSEvent) {
        guard isAnnotationActive, settings.touchDrawEnabled, activeTextField == nil else {
            super.touchesMoved(with: event)
            return
        }

        // In Trackpad Tablet mode, holding Space lets you slide the active drawing area smoothly to the cursor.
        if isSpaceHeldToGlide && settings.trackpadDrawMode == .tabletSurface {
            let windowPoint = window?.mouseLocationOutsideOfEventStream ?? event.locationInWindow
            tabletPadCenter = convert(windowPoint, from: nil)
            needsDisplay = true
            return
        }

        let touching = event.touches(matching: .touching, in: self)
        if touching.count >= 2 {
            handleMultiTouchInterruption(modifiers: event.modifierFlags)
            return
        }

        guard !suppressTouchUntilAllLifted, !isSpaceHeldToGlide, let touch = touching.first else {
            return
        }

        let point = canvasPoint(for: touch, event: event)
        if !isTouchDrawing {
            guard settings.activeTool != .select, settings.activeTool != .text else { return }
            isTouchDrawing = true
            touchStrokeStartedAt = Date.timeIntervalSinceReferenceDate
            touchMaxTravel = 0
            beginDrawingStroke(at: point, modifiers: event.modifierFlags)
            return
        }

        if let start = dragStartPoint {
            touchMaxTravel = max(touchMaxTravel, hypot(point.x - start.x, point.y - start.y))
        }
        continueDrawingStroke(to: point, modifiers: event.modifierFlags)
    }

    public override func mouseMoved(with event: NSEvent) {
        if isAnnotationActive && isSpaceHeldToGlide && settings.trackpadDrawMode == .tabletSurface {
            tabletPadCenter = convert(event.locationInWindow, from: nil)
            needsDisplay = true
            return
        }
        super.mouseMoved(with: event)
    }

    public override func touchesEnded(with event: NSEvent) {
        let remaining = event.touches(matching: .touching, in: self)
        if isTouchDrawing && remaining.isEmpty {
            finishDrawingStroke(modifiers: event.modifierFlags)
            isTouchDrawing = false
        }
        if remaining.isEmpty {
            suppressTouchUntilAllLifted = false
        }
    }

    public override func touchesCancelled(with event: NSEvent) {
        if isTouchDrawing {
            cancelInProgressStroke()
            isTouchDrawing = false
        }
        suppressTouchUntilAllLifted = false
    }

    private func handleMultiTouchInterruption(modifiers: NSEvent.ModifierFlags) {
        suppressTouchUntilAllLifted = true
        guard isTouchDrawing else { return }
        let elapsed = Date.timeIntervalSinceReferenceDate - touchStrokeStartedAt
        if elapsed < 0.14 && touchMaxTravel < 16 {
            // Two fingers landed together (e.g., 2-finger scroll) -> cancel accidental dot
            cancelInProgressStroke()
        } else {
            finishDrawingStroke(modifiers: modifiers)
        }
        isTouchDrawing = false
    }

    private func canvasPoint(for touch: NSTouch, event: NSEvent) -> CGPoint {
        switch settings.trackpadDrawMode {
        case .cursorGlide:
            let windowPoint = window?.mouseLocationOutsideOfEventStream ?? event.locationInWindow
            return convert(windowPoint, from: nil)
        case .tabletSurface:
            return ShapeConstraint.tabletSurfacePoint(
                normalizedTouch: touch.normalizedPosition,
                in: activeTabletPadRect
            )
        }
    }

    // MARK: - Pointer & Tablet Input

    public override func mouseDown(with event: NSEvent) {
        guard isAnnotationActive else { return }
        // If trackpad touch drawing already initiated a stroke, avoid creating a duplicate stroke.
        if isTouchDrawing { return }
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

        case .pen, .highlighter, .arrow, .rectangle, .ellipse:
            beginDrawingStroke(at: point, modifiers: event.modifierFlags)
        }
    }

    public override func mouseDragged(with event: NSEvent) {
        guard isAnnotationActive else { return }
        if isTouchDrawing { return }
        guard let start = dragStartPoint else { return }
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

        case .pen, .highlighter, .arrow, .rectangle, .ellipse:
            continueDrawingStroke(to: point, modifiers: event.modifierFlags)

        case .text:
            break
        }
    }

    public override func mouseUp(with event: NSEvent) {
        guard isAnnotationActive else { return }
        if isTouchDrawing { return }

        if settings.activeTool == .select {
            if let marquee = marqueeRect {
                document.selectItems(in: marquee, additive: event.modifierFlags.contains(.shift))
            }
            dragStartPoint = nil
            lastDragPoint = nil
            isDraggingSelection = false
            didRecordSelectionMoveUndo = false
            marqueeRect = nil
            needsDisplay = true
            onDocumentChanged?()
            return
        }

        finishDrawingStroke(modifiers: event.modifierFlags)
    }

    private func beginDrawingStroke(at point: CGPoint, modifiers: NSEvent.ModifierFlags) {
        dragStartPoint = point
        lastDragPoint = point
        activeGradientPair = settings.useRandomGradient ? Self.gradientPalette.randomElement() : nil

        switch settings.activeTool {
        case .pen, .highlighter:
            freehandPoints = [point]
            inProgressItem = buildFreehandItem(points: freehandPoints, modifiers: modifiers)
        case .arrow, .rectangle, .ellipse:
            inProgressItem = buildShapeItem(start: point, end: point, modifiers: modifiers)
        case .select, .text:
            break
        }
        needsDisplay = true
    }

    private func continueDrawingStroke(to point: CGPoint, modifiers: NSEvent.ModifierFlags) {
        guard let start = dragStartPoint else { return }

        switch settings.activeTool {
        case .pen, .highlighter:
            let previousBox = inProgressItem?.boundingBox
            if modifiers.contains(.shift) {
                let snapped = ShapeConstraint.constrainedLineEnd(from: start, to: point, shiftPressed: true)
                freehandPoints = [start, snapped]
            } else if let last = freehandPoints.last {
                if hypot(point.x - last.x, point.y - last.y) >= 1.5 {
                    freehandPoints.append(point)
                } else {
                    return
                }
            } else {
                freehandPoints.append(point)
            }
            inProgressItem = buildFreehandItem(points: freehandPoints, modifiers: modifiers)
            if let currentBox = inProgressItem?.boundingBox {
                let dirty = (previousBox?.union(currentBox) ?? currentBox).insetBy(dx: -24, dy: -24)
                setNeedsDisplay(dirty)
            } else {
                needsDisplay = true
            }

        case .arrow, .rectangle, .ellipse:
            let previousBox = inProgressItem?.boundingBox
            inProgressItem = buildShapeItem(start: start, end: point, modifiers: modifiers)
            if let currentBox = inProgressItem?.boundingBox {
                let dirty = (previousBox?.union(currentBox) ?? currentBox).insetBy(dx: -24, dy: -24)
                setNeedsDisplay(dirty)
            } else {
                needsDisplay = true
            }

        case .select, .text:
            break
        }
    }

    private func finishDrawingStroke(modifiers: NSEvent.ModifierFlags) {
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

        if var finalized = inProgressItem {
            let now = Date.timeIntervalSinceReferenceDate
            let invertAutoErase = modifiers.contains(.control)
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

    private func cancelInProgressStroke() {
        let dirty = inProgressItem?.boundingBox.insetBy(dx: -24, dy: -24)
        dragStartPoint = nil
        lastDragPoint = nil
        freehandPoints.removeAll()
        inProgressItem = nil
        if let dirty {
            setNeedsDisplay(dirty)
        } else {
            needsDisplay = true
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
        if !handleAnnotationKeyDown(event) {
            super.keyDown(with: event)
        }
    }

    public override func keyUp(with event: NSEvent) {
        if !handleAnnotationKeyUp(event) {
            super.keyUp(with: event)
        }
    }

    @discardableResult
    public func handleAnnotationKeyDown(_ event: NSEvent) -> Bool {
        guard isAnnotationActive, activeTextField == nil else {
            return false
        }

        let chars = event.charactersIgnoringModifiers?.lowercased() ?? ""
        let flags = event.modifierFlags

        if event.keyCode == 49 { // Space -> hold to glide cursor or reposition tablet pad without inking
            if !isSpaceHeldToGlide {
                isSpaceHeldToGlide = true
                if isTouchDrawing {
                    finishDrawingStroke(modifiers: event.modifierFlags)
                    isTouchDrawing = false
                }
                if settings.trackpadDrawMode == .tabletSurface, let win = window {
                    tabletPadCenter = convert(win.mouseLocationOutsideOfEventStream, from: nil)
                }
                needsDisplay = true
            }
            return true
        }

        if event.keyCode == 53 { // Escape
            onRequestExitAnnotation?()
            return true
        }

        if flags.contains(.command) {
            switch chars {
            case "z":
                if flags.contains(.shift) { document.redo() } else { document.undo() }
                needsDisplay = true
                onDocumentChanged?()
                return true
            case "c":
                document.copySelected()
                return true
            case "v":
                document.pasteClipboard(now: Date.timeIntervalSinceReferenceDate)
                needsDisplay = true
                onDocumentChanged?()
                return true
            default:
                return false
            }
        }

        if event.keyCode == 51 || event.keyCode == 117 { // Delete / Forward Delete
            document.deleteSelected()
            needsDisplay = true
            onDocumentChanged?()
            return true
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
        case "m":
            onSettingsUpdate? {
                $0.touchDrawEnabled = true
                $0.trackpadDrawMode = $0.trackpadDrawMode == .cursorGlide ? .tabletSurface : .cursorGlide
            }
        case "w": onRequestToggleWhiteboard?()
        case "c":
            document.clearAll()
            needsDisplay = true
            onDocumentChanged?()
        case "?", "/":
            onRequestToggleShortcutHelp?()
        default:
            return false
        }
        return true
    }

    @discardableResult
    public func handleAnnotationKeyUp(_ event: NSEvent) -> Bool {
        if event.keyCode == 49 { // Release Space -> resume trackpad touch-drawing
            isSpaceHeldToGlide = false
            needsDisplay = true
            return true
        }
        return false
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
