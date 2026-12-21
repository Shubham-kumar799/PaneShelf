import XCTest
@testable import PaneShelfCore

final class GeometryTests: XCTestCase {
    func testPrimaryScreenConversionRoundTrip() {
        let primaryHeight = 900.0
        let appKitVisible = ScreenRect(x: 0, y: 60, width: 1440, height: 815)

        let axFrame = CoordinateConverter.appKitToAccessibility(
            rect: appKitVisible,
            primaryScreenHeight: primaryHeight
        )
        XCTAssertEqual(axFrame, ScreenRect(x: 0, y: 25, width: 1440, height: 815))

        let roundTripped = CoordinateConverter.accessibilityToAppKit(
            rect: axFrame,
            primaryScreenHeight: primaryHeight
        )
        XCTAssertEqual(roundTripped, appKitVisible)
    }

    func testMultiMonitorConversions() {
        let primaryHeight = 900.0

        // Monitor to the right, top-aligned with primary (1920x1080)
        let rightScreen = ScreenRect(x: 1440, y: -180, width: 1920, height: 1080)
        XCTAssertEqual(
            CoordinateConverter.appKitToAccessibility(rect: rightScreen, primaryScreenHeight: primaryHeight),
            ScreenRect(x: 1440, y: 0, width: 1920, height: 1080)
        )

        // Monitor directly above primary
        let topScreen = ScreenRect(x: 0, y: 900, width: 1920, height: 1080)
        XCTAssertEqual(
            CoordinateConverter.appKitToAccessibility(rect: topScreen, primaryScreenHeight: primaryHeight),
            ScreenRect(x: 0, y: -1080, width: 1920, height: 1080)
        )

        // Monitor to the left, bottom-aligned with primary
        let leftScreen = ScreenRect(x: -1920, y: 0, width: 1920, height: 1080)
        XCTAssertEqual(
            CoordinateConverter.appKitToAccessibility(rect: leftScreen, primaryScreenHeight: primaryHeight),
            ScreenRect(x: -1920, y: -180, width: 1920, height: 1080)
        )
    }

    func testPointConversion() {
        let converted = CoordinateConverter.appKitToAccessibility(
            point: ScreenPoint(x: 320, y: 200),
            primaryScreenHeight: 900
        )
        XCTAssertEqual(converted, ScreenPoint(x: 320, y: 700))
    }

    func testUsableFrameWithLeftLockedSidebar() {
        let visible = ScreenRect(x: 0, y: 60, width: 1440, height: 815)
        let usable = CoordinateConverter.usableAccessibilityFrame(
            screenVisibleAppKitFrame: visible,
            primaryScreenHeight: 900,
            sidebarEdge: .left,
            sidebarWidth: 280,
            reservesSidebarSpace: true,
            outerPadding: 0
        )
        XCTAssertEqual(usable, ScreenRect(x: 280, y: 25, width: 1160, height: 815))
    }

    func testUsableFrameWithRightLockedSidebarAndPadding() {
        let visible = ScreenRect(x: 0, y: 60, width: 1440, height: 815)
        let usable = CoordinateConverter.usableAccessibilityFrame(
            screenVisibleAppKitFrame: visible,
            primaryScreenHeight: 900,
            sidebarEdge: .right,
            sidebarWidth: 280,
            reservesSidebarSpace: true,
            outerPadding: 10
        )
        XCTAssertEqual(usable, ScreenRect(x: 10, y: 35, width: 1140, height: 795))
    }

    func testUsableFrameWithAutoHideDoesNotReserveSpace() {
        let visible = ScreenRect(x: 0, y: 60, width: 1440, height: 815)
        let usable = CoordinateConverter.usableAccessibilityFrame(
            screenVisibleAppKitFrame: visible,
            primaryScreenHeight: 900,
            sidebarEdge: .left,
            sidebarWidth: 280,
            reservesSidebarSpace: false,
            outerPadding: 0
        )
        XCTAssertEqual(usable, ScreenRect(x: 0, y: 25, width: 1440, height: 815))
    }
}
