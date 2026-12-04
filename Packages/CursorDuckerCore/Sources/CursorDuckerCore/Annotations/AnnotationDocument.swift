import CoreGraphics
import Foundation

/// Pure vector annotation document supporting selection, move, copy/paste,
/// undo/redo, clear, text resizing, and per-item auto-erase scheduling.
public struct AnnotationDocument: Equatable, Sendable {
    public private(set) var items: [AnnotationItem]
    public private(set) var selectedIDs: Set<UUID>
    private var undoStack: [[AnnotationItem]]
    private var redoStack: [[AnnotationItem]]
    private var clipboard: [AnnotationItem]
    private let maxUndoDepth: Int

    public init(items: [AnnotationItem] = [], maxUndoDepth: Int = 50) {
        self.items = items
        self.selectedIDs = []
        self.undoStack = []
        self.redoStack = []
        self.clipboard = []
        self.maxUndoDepth = maxUndoDepth
    }

    public var canUndo: Bool { !undoStack.isEmpty }
    public var canRedo: Bool { !redoStack.isEmpty }
    public var hasSelection: Bool { !selectedIDs.isEmpty }
    public var hasClipboard: Bool { !clipboard.isEmpty }

    public mutating func addItem(_ item: AnnotationItem) {
        pushUndoState()
        items.append(item)
    }

    public mutating func updateText(id: UUID, content: String, fontSize: CGFloat? = nil) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        guard case .text(let origin, _, let fontName, let existingSize) = items[idx].geometry else { return }
        pushUndoState()
        items[idx].geometry = .text(
            origin: origin,
            content: content,
            fontName: fontName,
            fontSize: min(max(fontSize ?? existingSize, 12), 160)
        )
    }

    public mutating func resizeText(at point: CGPoint, deltaSize: CGFloat) -> Bool {
        guard let idx = items.lastIndex(where: { item in
            if case .text = item.geometry {
                return item.hitTest(point: point)
            }
            return false
        }) else {
            return false
        }
        guard case .text(let origin, let content, let fontName, let existingSize) = items[idx].geometry else {
            return false
        }
        let nextSize = min(max(existingSize + deltaSize, 12), 160)
        guard nextSize != existingSize else { return true }
        items[idx].geometry = .text(origin: origin, content: content, fontName: fontName, fontSize: nextSize)
        return true
    }

    public mutating func selectItem(at point: CGPoint, additive: Bool = false) -> UUID? {
        if let hit = items.last(where: { $0.hitTest(point: point) }) {
            if additive {
                if selectedIDs.contains(hit.id) {
                    selectedIDs.remove(hit.id)
                } else {
                    selectedIDs.insert(hit.id)
                }
            } else {
                selectedIDs = [hit.id]
            }
            return hit.id
        } else {
            if !additive {
                selectedIDs.removeAll()
            }
            return nil
        }
    }

    public mutating func selectItems(in rect: CGRect, additive: Bool = false) {
        let standardized = rect.standardized
        let matching = items.filter { $0.boundingBox.intersects(standardized) }.map(\.id)
        if additive {
            selectedIDs.formUnion(matching)
        } else {
            selectedIDs = Set(matching)
        }
    }

    public mutating func clearSelection() {
        selectedIDs.removeAll()
    }

    /// Commits a move of all currently selected items (pushing a single undo snapshot).
    public mutating func moveSelected(by delta: CGSize, recordUndo: Bool = true) {
        guard !selectedIDs.isEmpty, delta != .zero else { return }
        if recordUndo {
            pushUndoState()
        }
        for idx in items.indices where selectedIDs.contains(items[idx].id) {
            items[idx] = items[idx].translated(by: delta)
        }
    }

    public mutating func copySelected() {
        let selected = items.filter { selectedIDs.contains($0.id) }
        if !selected.isEmpty {
            clipboard = selected
        }
    }

    @discardableResult
    public mutating func pasteClipboard(offset: CGSize = CGSize(width: 24, height: -24), now: TimeInterval = 0) -> [UUID] {
        guard !clipboard.isEmpty else { return [] }
        pushUndoState()
        var newIDs: [UUID] = []
        for template in clipboard {
            let shifted = template.translated(by: offset)
            let pasted = AnnotationItem(
                id: UUID(),
                geometry: shifted.geometry,
                color: shifted.color,
                secondaryGradientColor: shifted.secondaryGradientColor,
                lineWidth: shifted.lineWidth,
                opacity: shifted.opacity,
                createdAt: now,
                expiresAt: nil
            )
            items.append(pasted)
            newIDs.append(pasted.id)
        }
        selectedIDs = Set(newIDs)
        // Update clipboard so consecutive pastes cascade smoothly.
        clipboard = items.filter { selectedIDs.contains($0.id) }
        return newIDs
    }

    public mutating func deleteSelected() {
        guard !selectedIDs.isEmpty else { return }
        pushUndoState()
        items.removeAll { selectedIDs.contains($0.id) }
        selectedIDs.removeAll()
    }

    public mutating func clearAll() {
        guard !items.isEmpty else { return }
        pushUndoState()
        items.removeAll()
        selectedIDs.removeAll()
    }

    public mutating func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(items)
        items = previous
        selectedIDs.formIntersection(Set(items.map(\.id)))
    }

    public mutating func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(items)
        items = next
        selectedIDs.formIntersection(Set(items.map(\.id)))
    }

    /// Removes items whose auto-erase deadline has elapsed. Returns true if anything changed.
    @discardableResult
    public mutating func purgeExpired(at now: TimeInterval) -> Bool {
        let beforeCount = items.count
        items.removeAll { item in
            if let expiresAt = item.expiresAt {
                return now >= expiresAt
            }
            return false
        }
        let changed = items.count != beforeCount
        if changed {
            selectedIDs.formIntersection(Set(items.map(\.id)))
        }
        return changed
    }

    public func hasPendingAutoEraseItems() -> Bool {
        items.contains { $0.expiresAt != nil }
    }

    /// Effective auto-erase expiration timestamp considering the user's setting
    /// and whether the temporary inversion modifier is held while drawing.
    public static func expirationTimestamp(
        now: TimeInterval,
        autoEraseEnabled: Bool,
        invertAutoEraseModifier: Bool,
        delay: TimeInterval
    ) -> TimeInterval? {
        let shouldAutoErase = invertAutoEraseModifier ? !autoEraseEnabled : autoEraseEnabled
        return shouldAutoErase ? (now + max(delay, 0.2)) : nil
    }

    private mutating func pushUndoState() {
        undoStack.append(items)
        if undoStack.count > maxUndoDepth {
            undoStack.removeFirst(undoStack.count - maxUndoDepth)
        }
        redoStack.removeAll()
    }
}
