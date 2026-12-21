import XCTest
@testable import PaneShelfCore

final class KeyboardNavigatorTests: XCTestCase {
    func testEmptyListHandling() {
        var nav = KeyboardNavigator()
        XCTAssertNil(nav.moveDown(in: []))
        XCTAssertNil(nav.moveUp(in: []))
        nav.select("a")
        nav.sync(visibleIDs: [])
        XCTAssertNil(nav.selectedID)
    }

    func testWrapAroundNavigation() {
        var nav = KeyboardNavigator()
        let ids = ["w1", "w2", "w3"]

        XCTAssertEqual(nav.moveDown(in: ids), "w1")
        XCTAssertEqual(nav.moveDown(in: ids), "w2")
        XCTAssertEqual(nav.moveDown(in: ids), "w3")
        XCTAssertEqual(nav.moveDown(in: ids), "w1")

        XCTAssertEqual(nav.moveUp(in: ids), "w3")
        XCTAssertEqual(nav.moveUp(in: ids), "w2")

        nav.reset()
        XCTAssertNil(nav.selectedID)
        XCTAssertEqual(nav.moveUp(in: ids), "w3")
    }

    func testSyncAfterWindowRemoval() {
        var nav = KeyboardNavigator(selectedID: "w2")
        nav.sync(visibleIDs: ["w1", "w2", "w3"])
        XCTAssertEqual(nav.selectedID, "w2")

        nav.sync(visibleIDs: ["w1", "w3"])
        XCTAssertNil(nav.selectedID)
    }

    func testWindowFilterMultiTokenMatching() {
        let item = WindowFilterItem(
            title: "PaneShelf SidebarPanelController.swift",
            appName: "Xcode",
            bundleIdentifier: "com.apple.dt.Xcode",
            subtitle: "~/Projects/PaneShelf",
            shelfName: "Work"
        )

        XCTAssertTrue(WindowFilter.matches(item: item, query: ""))
        XCTAssertTrue(WindowFilter.matches(item: item, query: "   "))
        XCTAssertTrue(WindowFilter.matches(item: item, query: "xcode sidebar"))
        XCTAssertTrue(WindowFilter.matches(item: item, query: "WORK panel"))
        XCTAssertTrue(WindowFilter.matches(item: item, query: "com.apple.dt ~/projects"))
        XCTAssertFalse(WindowFilter.matches(item: item, query: "xcode slack"))
    }
}
