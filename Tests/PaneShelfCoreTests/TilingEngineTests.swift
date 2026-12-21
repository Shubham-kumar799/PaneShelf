import XCTest
@testable import PaneShelfCore

final class TilingEngineTests: XCTestCase {
    private let usable = ScreenRect(x: 200, y: 25, width: 1000, height: 800)
    private let gap = 10.0

    func testAllTwelveSingleTilePositions() {
        XCTAssertEqual(
            TilingEngine.frame(for: .leftHalf, in: usable, gap: gap),
            ScreenRect(x: 210, y: 35, width: 485, height: 780)
        )
        XCTAssertEqual(
            TilingEngine.frame(for: .rightHalf, in: usable, gap: gap),
            ScreenRect(x: 705, y: 35, width: 485, height: 780)
        )
        XCTAssertEqual(
            TilingEngine.frame(for: .topHalf, in: usable, gap: gap),
            ScreenRect(x: 210, y: 35, width: 980, height: 385)
        )
        XCTAssertEqual(
            TilingEngine.frame(for: .bottomHalf, in: usable, gap: gap),
            ScreenRect(x: 210, y: 430, width: 980, height: 385)
        )
        XCTAssertEqual(
            TilingEngine.frame(for: .topLeft, in: usable, gap: gap),
            ScreenRect(x: 210, y: 35, width: 485, height: 385)
        )
        XCTAssertEqual(
            TilingEngine.frame(for: .topRight, in: usable, gap: gap),
            ScreenRect(x: 705, y: 35, width: 485, height: 385)
        )
        XCTAssertEqual(
            TilingEngine.frame(for: .bottomLeft, in: usable, gap: gap),
            ScreenRect(x: 210, y: 430, width: 485, height: 385)
        )
        XCTAssertEqual(
            TilingEngine.frame(for: .bottomRight, in: usable, gap: gap),
            ScreenRect(x: 705, y: 430, width: 485, height: 385)
        )
        XCTAssertEqual(
            TilingEngine.frame(for: .leftTwoThirds, in: usable, gap: gap),
            ScreenRect(x: 210, y: 35, width: 646, height: 780)
        )
        XCTAssertEqual(
            TilingEngine.frame(for: .rightThird, in: usable, gap: gap),
            ScreenRect(x: 866, y: 35, width: 324, height: 780)
        )
        XCTAssertEqual(
            TilingEngine.frame(for: .maximize, in: usable, gap: gap),
            ScreenRect(x: 210, y: 35, width: 980, height: 780)
        )
        XCTAssertEqual(
            TilingEngine.frame(for: .center, in: usable, gap: gap),
            ScreenRect(x: 347, y: 129, width: 706, height: 593)
        )
    }

    func testGapSymmetryForHalvesAndThirds() {
        let left = TilingEngine.frame(for: .leftHalf, in: usable, gap: gap)
        let right = TilingEngine.frame(for: .rightHalf, in: usable, gap: gap)
        XCTAssertEqual(left.minX - usable.minX, gap)
        XCTAssertEqual(right.minX - left.maxX, gap)
        XCTAssertEqual(usable.maxX - right.maxX, gap)

        let twoThird = TilingEngine.frame(for: .leftTwoThirds, in: usable, gap: gap)
        let oneThird = TilingEngine.frame(for: .rightThird, in: usable, gap: gap)
        XCTAssertEqual(oneThird.minX - twoThird.maxX, gap)
        XCTAssertEqual(usable.maxX - oneThird.maxX, gap)
    }

    func testGroupLayoutsHandleZeroAndOneWindow() {
        for layout in GroupTileLayout.allCases {
            XCTAssertTrue(TilingEngine.groupFrames(count: 0, layout: layout, in: usable, gap: gap).isEmpty)
            let single = TilingEngine.groupFrames(count: 1, layout: layout, in: usable, gap: gap)
            XCTAssertEqual(single.count, 1)
            XCTAssertEqual(single[0].height, 780)
        }
    }

    func testVerticalStacksAlignmentAndCoverage() {
        let leftStack = TilingEngine.groupFrames(count: 3, layout: .verticalStackLeft, in: usable, gap: gap)
        let centerStack = TilingEngine.groupFrames(count: 3, layout: .verticalStackCenter, in: usable, gap: gap)
        let rightStack = TilingEngine.groupFrames(count: 3, layout: .verticalStackRight, in: usable, gap: gap)

        XCTAssertEqual(leftStack.count, 3)
        XCTAssertEqual(leftStack[0].minX, 210)
        XCTAssertEqual(leftStack[0].width, 588)
        XCTAssertEqual(leftStack[2].maxY, 815)

        XCTAssertEqual(centerStack[0].minX, 406)
        XCTAssertEqual(rightStack[0].maxX, 1190)

        for index in 0..<2 {
            XCTAssertEqual(leftStack[index + 1].minY - leftStack[index].maxY, gap)
        }
    }

    func testSideBySideColumns() {
        for count in 2...5 {
            let frames = TilingEngine.groupFrames(count: count, layout: .sideBySideColumns, in: usable, gap: gap)
            XCTAssertEqual(frames.count, count)
            XCTAssertEqual(frames.first?.minX, 210)
            XCTAssertEqual(frames.last?.maxX, 1190)
            for idx in 0..<(count - 1) {
                XCTAssertEqual(frames[idx + 1].minX - frames[idx].maxX, gap)
            }
        }
    }

    func testAutoGridFillsLastRow() {
        let grid3 = TilingEngine.groupFrames(count: 3, layout: .autoGrid, in: usable, gap: gap)
        XCTAssertEqual(grid3.count, 3)
        XCTAssertEqual(grid3[0].minY, grid3[1].minY)
        XCTAssertEqual(grid3[2].minX, 210)
        XCTAssertEqual(grid3[2].maxX, 1190)
        XCTAssertEqual(grid3[2].maxY, 815)

        let grid4 = TilingEngine.groupFrames(count: 4, layout: .autoGrid, in: usable, gap: gap)
        XCTAssertEqual(grid4.count, 4)
        XCTAssertEqual(grid4[0], ScreenRect(x: 210, y: 35, width: 485, height: 385))
        XCTAssertEqual(grid4[3], ScreenRect(x: 705, y: 430, width: 485, height: 385))

        let grid5 = TilingEngine.groupFrames(count: 5, layout: .autoGrid, in: usable, gap: gap)
        XCTAssertEqual(grid5.count, 5)
        // 3 columns, 2 rows -> row 0 has 3 windows, row 1 has 2 full-width-balanced windows
        XCTAssertEqual(grid5[2].maxX, 1190)
        XCTAssertEqual(grid5[3].minX, 210)
        XCTAssertEqual(grid5[4].maxX, 1190)
        XCTAssertEqual(grid5[4].maxY, 815)
    }
}
