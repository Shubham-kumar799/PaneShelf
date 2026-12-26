import XCTest
@testable import PaneShelfCore

final class HoverHitTestingTests: XCTestCase {
    func testTopLeftPointerConversion() {
        let panelHeight = 800.0

        XCTAssertEqual(
            HoverHitTester.topLeftPointer(mouseInWindow: ScreenPoint(x: 0, y: 800), panelHeight: panelHeight),
            ScreenPoint(x: 0, y: 0)
        )
        XCTAssertEqual(
            HoverHitTester.topLeftPointer(mouseInWindow: ScreenPoint(x: 0, y: 0), panelHeight: panelHeight),
            ScreenPoint(x: 0, y: 800)
        )
        XCTAssertEqual(
            HoverHitTester.topLeftPointer(mouseInWindow: ScreenPoint(x: 120, y: 650), panelHeight: panelHeight),
            ScreenPoint(x: 120, y: 150)
        )
    }

    func testSingleDisjointTargetMatched() {
        let headerButton = HoverTargetRect(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            rect: ScreenRect(x: 240, y: 12, width: 24, height: 24),
            clippedToScrollViewport: false
        )
        let sectionHeader = HoverTargetRect(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!,
            rect: ScreenRect(x: 8, y: 100, width: 264, height: 28),
            clippedToScrollViewport: true
        )
        let windowRow = HoverTargetRect(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000003")!,
            rect: ScreenRect(x: 8, y: 132, width: 264, height: 42),
            clippedToScrollViewport: true
        )
        let targets = [headerButton, sectionHeader, windowRow]
        let viewport = ScreenRect(x: 0, y: 90, width: 280, height: 670)

        XCTAssertEqual(
            HoverHitTester.hitTest(pointer: ScreenPoint(x: 250, y: 20), targets: targets, scrollViewport: viewport),
            headerButton.id
        )
        XCTAssertEqual(
            HoverHitTester.hitTest(pointer: ScreenPoint(x: 40, y: 112), targets: targets, scrollViewport: viewport),
            sectionHeader.id
        )
        XCTAssertEqual(
            HoverHitTester.hitTest(pointer: ScreenPoint(x: 40, y: 150), targets: targets, scrollViewport: viewport),
            windowRow.id
        )
        // Empty space / padding matches nothing.
        XCTAssertNil(
            HoverHitTester.hitTest(pointer: ScreenPoint(x: 100, y: 50), targets: targets, scrollViewport: viewport)
        )
        XCTAssertNil(
            HoverHitTester.hitTest(pointer: ScreenPoint(x: 4, y: 150), targets: targets, scrollViewport: viewport)
        )
    }

    func testHalfOpenBoundaryBetweenAdjacentRows() {
        let row1 = HoverTargetRect(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000010")!,
            rect: ScreenRect(x: 0, y: 0, width: 260, height: 40),
            clippedToScrollViewport: true
        )
        let row2 = HoverTargetRect(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000020")!,
            rect: ScreenRect(x: 0, y: 40, width: 260, height: 40),
            clippedToScrollViewport: true
        )
        let viewport = ScreenRect(x: 0, y: 0, width: 280, height: 400)

        XCTAssertEqual(
            HoverHitTester.hitTest(pointer: ScreenPoint(x: 50, y: 39.9), targets: [row1, row2], scrollViewport: viewport),
            row1.id
        )
        XCTAssertEqual(
            HoverHitTester.hitTest(pointer: ScreenPoint(x: 50, y: 40.0), targets: [row1, row2], scrollViewport: viewport),
            row2.id
        )
    }

    func testScrollViewportClippingPreventsScrolledOffRowFromMatchingHeaderArea() {
        let headerButton = HoverTargetRect(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000100")!,
            rect: ScreenRect(x: 20, y: 10, width: 24, height: 24),
            clippedToScrollViewport: false
        )
        let scrolledUpRow = HoverTargetRect(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000200")!,
            rect: ScreenRect(x: 8, y: 5, width: 264, height: 110),
            clippedToScrollViewport: true
        )
        let viewport = ScreenRect(x: 0, y: 90, width: 280, height: 500)
        let targets = [scrolledUpRow, headerButton]

        // Pointer inside header button overlapping the clipped-off portion of scrolledUpRow.
        XCTAssertEqual(
            HoverHitTester.hitTest(pointer: ScreenPoint(x: 25, y: 20), targets: targets, scrollViewport: viewport),
            headerButton.id
        )
        // Pointer in header area above scrollViewport misses scrolledUpRow.
        XCTAssertNil(
            HoverHitTester.hitTest(pointer: ScreenPoint(x: 150, y: 40), targets: targets, scrollViewport: viewport)
        )
        // Visible portion of scrolledUpRow inside scrollViewport still matches.
        XCTAssertEqual(
            HoverHitTester.hitTest(pointer: ScreenPoint(x: 150, y: 100), targets: targets, scrollViewport: viewport),
            scrolledUpRow.id
        )
    }

    func testSmallestAreaWinsOnOverlap() {
        let outer = HoverTargetRect(
            id: UUID(uuidString: "00000000-0000-0000-0000-00000000000a")!,
            rect: ScreenRect(x: 0, y: 0, width: 200, height: 100),
            clippedToScrollViewport: false
        )
        let inner = HoverTargetRect(
            id: UUID(uuidString: "00000000-0000-0000-0000-00000000000b")!,
            rect: ScreenRect(x: 40, y: 20, width: 40, height: 40),
            clippedToScrollViewport: false
        )

        XCTAssertEqual(
            HoverHitTester.hitTest(pointer: ScreenPoint(x: 50, y: 30), targets: [outer, inner], scrollViewport: nil),
            inner.id
        )
        XCTAssertEqual(
            HoverHitTester.hitTest(pointer: ScreenPoint(x: 10, y: 10), targets: [outer, inner], scrollViewport: nil),
            outer.id
        )
    }
}
