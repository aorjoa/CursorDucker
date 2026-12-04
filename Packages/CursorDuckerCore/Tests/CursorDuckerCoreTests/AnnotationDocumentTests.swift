import CoreGraphics
import CursorDuckerCore
import XCTest

final class AnnotationDocumentTests: XCTestCase {
    func testShapeConstraintsWithShift() {
        // Horizontal snap
        let snapped = ShapeConstraint.constrainedLineEnd(
            from: CGPoint(x: 100, y: 100),
            to: CGPoint(x: 200, y: 110),
            shiftPressed: true
        )
        XCTAssertEqual(snapped.y, 100, accuracy: 0.01)

        // Square constraint
        let square = ShapeConstraint.constrainedRect(
            from: CGPoint(x: 50, y: 50),
            to: CGPoint(x: 130, y: 90),
            shiftPressed: true
        )
        XCTAssertEqual(square.width, square.height, accuracy: 0.01)
        XCTAssertEqual(square.width, 80, accuracy: 0.01)
    }

    func testSelectionMoveCopyPasteDeleteAndUndoRedo() {
        var doc = AnnotationDocument()
        let rectItem = AnnotationItem(
            geometry: .rectangle(rect: CGRect(x: 10, y: 10, width: 100, height: 80), filled: true),
            color: .coral,
            lineWidth: 4
        )
        doc.addItem(rectItem)
        XCTAssertEqual(doc.items.count, 1)

        // Select by clicking inside filled rect
        let hitID = doc.selectItem(at: CGPoint(x: 50, y: 40))
        XCTAssertEqual(hitID, rectItem.id)

        // Move selected
        doc.moveSelected(by: CGSize(width: 20, height: 30))
        if case .rectangle(let movedRect, _) = doc.items[0].geometry {
            XCTAssertEqual(movedRect.origin.x, 30, accuracy: 0.01)
            XCTAssertEqual(movedRect.origin.y, 40, accuracy: 0.01)
        } else {
            XCTFail("Expected rectangle")
        }

        // Copy & paste
        doc.copySelected()
        let pastedIDs = doc.pasteClipboard(offset: CGSize(width: 15, height: 15), now: 5.0)
        XCTAssertEqual(pastedIDs.count, 1)
        XCTAssertEqual(doc.items.count, 2)

        // Delete selected (the pasted item)
        doc.deleteSelected()
        XCTAssertEqual(doc.items.count, 1)

        // Undo restores deleted item
        doc.undo()
        XCTAssertEqual(doc.items.count, 2)

        // Redo deletes it again
        doc.redo()
        XCTAssertEqual(doc.items.count, 1)

        // Clear all and undo
        doc.clearAll()
        XCTAssertTrue(doc.items.isEmpty)
        doc.undo()
        XCTAssertEqual(doc.items.count, 1)
    }

    func testAutoErasePurgeAndModifierInversion() {
        var doc = AnnotationDocument()
        let normalExp = AnnotationDocument.expirationTimestamp(
            now: 10.0,
            autoEraseEnabled: true,
            invertAutoEraseModifier: false,
            delay: 3.0
        )
        XCTAssertEqual(normalExp, 13.0)

        let invertedExp = AnnotationDocument.expirationTimestamp(
            now: 10.0,
            autoEraseEnabled: true,
            invertAutoEraseModifier: true,
            delay: 3.0
        )
        XCTAssertNil(invertedExp)

        doc.addItem(AnnotationItem(geometry: .arrow(start: .zero, end: CGPoint(x: 50, y: 50)), color: .sky, expiresAt: normalExp))
        doc.addItem(AnnotationItem(geometry: .arrow(start: .zero, end: CGPoint(x: 80, y: 20)), color: .amber, expiresAt: invertedExp))

        XCTAssertFalse(doc.purgeExpired(at: 12.5))
        XCTAssertEqual(doc.items.count, 2)

        XCTAssertTrue(doc.purgeExpired(at: 13.1))
        XCTAssertEqual(doc.items.count, 1)
    }

    func testScrollResizeTextItem() {
        var doc = AnnotationDocument()
        let text = AnnotationItem(
            geometry: .text(origin: CGPoint(x: 100, y: 100), content: "Hello", fontName: "Helvetica Neue", fontSize: 28),
            color: .coral
        )
        doc.addItem(text)
        let resized = doc.resizeText(at: CGPoint(x: 120, y: 115), deltaSize: 6)
        XCTAssertTrue(resized)
        if case .text(_, _, _, let size) = doc.items[0].geometry {
            XCTAssertEqual(size, 34, accuracy: 0.01)
        } else {
            XCTFail("Expected text")
        }
    }

    func testTabletSurfaceTrackpadMappingClampsAndReachesAllCorners() {
        let screenBounds = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let padRect = ShapeConstraint.tabletRegionRect(in: screenBounds, scale: 0.45)
        XCTAssertEqual(padRect.width, 648, accuracy: 0.5)
        XCTAssertEqual(padRect.height, 405, accuracy: 0.5)
        XCTAssertEqual(padRect.midX, 720, accuracy: 0.5)
        XCTAssertEqual(padRect.midY, 450, accuracy: 0.5)

        let center = ShapeConstraint.tabletSurfacePoint(normalizedTouch: CGPoint(x: 0.5, y: 0.5), in: padRect)
        XCTAssertEqual(center.x, padRect.midX, accuracy: 0.01)
        XCTAssertEqual(center.y, padRect.midY, accuracy: 0.01)

        // Near edges (inside 4% bezel margin) clamp cleanly to exact pad corners
        let bottomLeft = ShapeConstraint.tabletSurfacePoint(normalizedTouch: CGPoint(x: 0.02, y: 0.02), in: padRect)
        XCTAssertEqual(bottomLeft.x, padRect.minX, accuracy: 0.01)
        XCTAssertEqual(bottomLeft.y, padRect.minY, accuracy: 0.01)

        let topRight = ShapeConstraint.tabletSurfacePoint(normalizedTouch: CGPoint(x: 0.98, y: 0.98), in: padRect)
        XCTAssertEqual(topRight.x, padRect.maxX, accuracy: 0.01)
        XCTAssertEqual(topRight.y, padRect.maxY, accuracy: 0.01)

        // Repositioned pad clamps cleanly inside screen margins
        let cornerPad = ShapeConstraint.tabletRegionRect(in: screenBounds, center: CGPoint(x: 0, y: 0), scale: 0.45)
        XCTAssertEqual(cornerPad.minX, 24, accuracy: 0.01)
        XCTAssertEqual(cornerPad.minY, 24, accuracy: 0.01)
    }
}
