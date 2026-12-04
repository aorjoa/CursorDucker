import CoreGraphics
import CursorDuckerCore
import XCTest

final class DisplayGeometryTests: XCTestCase {
    private let displays: [DisplayDescriptor] = [
        // Main Retina display at origin
        DisplayDescriptor(id: 1, frame: CGRect(x: 0, y: 0, width: 1512, height: 982), backingScaleFactor: 2.0),
        // External 1x display positioned to the LEFT of main (negative X)
        DisplayDescriptor(id: 2, frame: CGRect(x: -1920, y: 0, width: 1920, height: 1080), backingScaleFactor: 1.0),
        // External display positioned ABOVE main (positive Y above 982)
        DisplayDescriptor(id: 3, frame: CGRect(x: 0, y: 982, width: 2560, height: 1440), backingScaleFactor: 2.0),
        // External display positioned BELOW main (negative Y)
        DisplayDescriptor(id: 4, frame: CGRect(x: 0, y: -1080, width: 1920, height: 1080), backingScaleFactor: 1.0),
    ]

    func testCenterAndCornersOfPrimaryDisplayStayAccurate() {
        let primary = displays[0]
        let samplePoints: [(CGPoint, CGPoint)] = [
            (CGPoint(x: 756, y: 491), CGPoint(x: 756, y: 491)), // center
            (CGPoint(x: 0, y: 0), CGPoint(x: 0, y: 0)),         // bottom-left
            (CGPoint(x: 1512, y: 0), CGPoint(x: 1512, y: 0)),   // bottom-right boundary
            (CGPoint(x: 0, y: 981.5), CGPoint(x: 0, y: 981.5)), // top-left
            (CGPoint(x: 1512, y: 981.5), CGPoint(x: 1512, y: 981.5)), // top-right boundary
        ]

        for (globalPt, expectedLocal) in samplePoints {
            let active = DisplayGeometry.activeDisplay(containing: globalPt, in: [primary])
            XCTAssertEqual(active?.id, primary.id)
            let local = DisplayGeometry.localPoint(fromGlobal: globalPt, in: primary)
            XCTAssertEqual(local.x, expectedLocal.x, accuracy: 0.01)
            XCTAssertEqual(local.y, expectedLocal.y, accuracy: 0.01)
        }
    }

    func testMonitorLeftOfPrimaryWithNegativeXCoordinates() {
        let leftPoint = CGPoint(x: -960, y: 540)
        let active = DisplayGeometry.activeDisplay(containing: leftPoint, in: displays)
        XCTAssertEqual(active?.id, 2)
        let local = DisplayGeometry.localPoint(fromGlobal: leftPoint, in: active!)
        XCTAssertEqual(local.x, 960, accuracy: 0.01)
        XCTAssertEqual(local.y, 540, accuracy: 0.01)
    }

    func testMonitorAbovePrimaryDisplay() {
        let topPoint = CGPoint(x: 1280, y: 2422) // exact top edge of display 3
        let active = DisplayGeometry.activeDisplay(containing: topPoint, in: displays)
        XCTAssertEqual(active?.id, 3)
        let local = DisplayGeometry.localPoint(fromGlobal: topPoint, in: active!)
        XCTAssertEqual(local.x, 1280, accuracy: 0.01)
        XCTAssertEqual(local.y, 1440, accuracy: 0.01)
    }

    func testMonitorBelowPrimaryWithNegativeYCoordinates() {
        let bottomPoint = CGPoint(x: 400, y: -500)
        let active = DisplayGeometry.activeDisplay(containing: bottomPoint, in: displays)
        XCTAssertEqual(active?.id, 4)
        let local = DisplayGeometry.localPoint(fromGlobal: bottomPoint, in: active!)
        XCTAssertEqual(local.x, 400, accuracy: 0.01)
        XCTAssertEqual(local.y, 580, accuracy: 0.01)
    }

    func testCaptureCropRectFlipsYAndClampsToDisplayBounds() {
        let crop = DisplayGeometry.captureCropRect(
            centerLocalPoint: CGPoint(x: 100, y: 900),
            displaySize: CGSize(width: 1000, height: 1000),
            lensDiameter: 200,
            zoomFactor: 2.0
        )
        // Crop size = 200 / 2 = 100x100; flipped Y center = 1000 - 900 = 100 -> origin (50, 50)
        XCTAssertEqual(crop.origin.x, 50, accuracy: 0.01)
        XCTAssertEqual(crop.origin.y, 50, accuracy: 0.01)
        XCTAssertEqual(crop.width, 100, accuracy: 0.01)
        XCTAssertEqual(crop.height, 100, accuracy: 0.01)

        // Clamped near corner
        let edgeCrop = DisplayGeometry.captureCropRect(
            centerLocalPoint: CGPoint(x: 5, y: 995),
            displaySize: CGSize(width: 1000, height: 1000),
            lensDiameter: 200,
            zoomFactor: 2.0
        )
        XCTAssertEqual(edgeCrop.origin.x, 0, accuracy: 0.01)
        XCTAssertEqual(edgeCrop.origin.y, 0, accuracy: 0.01)
    }
}
