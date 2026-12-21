import XCTest
@testable import PaneShelfCore

final class ShelfStoreTests: XCTestCase {
    private var tempDir: URL!
    private var storageURL: URL!

    override func setUp() {
        super.setUp()
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PaneShelfTests-\(UUID().uuidString)", isDirectory: true)
        storageURL = tempDir.appendingPathComponent("shelves.json")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: tempDir)
        super.tearDown()
    }

    func testDefaultSeedingOnFirstLaunchOnly() {
        let store = ShelfStore(storageURL: storageURL, seedDefaultsIfMissing: true)
        XCTAssertEqual(store.shelves.map(\.name), ["Work", "Reference", "Comms"])

        store.deleteShelf(id: store.shelves[0].id)
        let reloaded = ShelfStore(storageURL: storageURL, seedDefaultsIfMissing: true)
        XCTAssertEqual(reloaded.shelves.map(\.name), ["Reference", "Comms"])
    }

    func testShelfCRUDAndReordering() {
        let store = ShelfStore(storageURL: storageURL, seedDefaultsIfMissing: false)
        let a = store.createShelf(name: "Alpha", colorHex: "#111111", iconName: "star.fill")
        let b = store.createShelf(name: "Beta", colorHex: "#222222", iconName: "hammer.fill")
        let c = store.createShelf(name: "Gamma", colorHex: "#333333", iconName: "globe")

        XCTAssertEqual(store.shelves.map(\.id), [a.id, b.id, c.id])

        store.renameShelf(id: b.id, to: "Beta Renamed")
        XCTAssertEqual(store.shelf(id: b.id)?.name, "Beta Renamed")

        store.updateShelfStyle(id: b.id, colorHex: "#444444", iconName: "book.fill")
        XCTAssertEqual(store.shelf(id: b.id)?.colorHex, "#444444")
        XCTAssertEqual(store.shelf(id: b.id)?.iconName, "book.fill")

        store.reorderShelf(draggedID: c.id, before: a.id)
        XCTAssertEqual(store.shelves.map(\.id), [c.id, a.id, b.id])
        XCTAssertEqual(store.shelves.map(\.sortOrder), [0, 1, 2])

        store.reorderShelf(draggedID: c.id, before: nil)
        XCTAssertEqual(store.shelves.map(\.id), [a.id, b.id, c.id])

        store.deleteShelf(id: b.id)
        XCTAssertEqual(store.shelves.map(\.id), [a.id, c.id])
        XCTAssertEqual(store.shelves.map(\.sortOrder), [0, 1])
    }

    func testCrossAppSingleShelfAssignmentAndFuzzyMatching() {
        let store = ShelfStore(storageURL: storageURL, seedDefaultsIfMissing: false)
        let dev = store.createShelf(name: "Dev")
        let review = store.createShelf(name: "Review")

        let editorClean = WindowSignature(
            bundleIdentifier: "com.apple.TextEdit",
            title: "Architecture.md",
            documentPath: nil
        )
        let editorDirty = WindowSignature(
            bundleIdentifier: "com.apple.TextEdit",
            title: "Architecture.md — Edited",
            documentPath: nil
        )

        XCTAssertEqual(WindowSignature.normalizeTitle("notes.txt*"), "notes.txt")
        XCTAssertEqual(WindowSignature.normalizeTitle("• Draft Plan — Edited"), "Draft Plan")
        XCTAssertTrue(editorClean.matches(editorDirty))

        store.assign(signature: editorClean, toShelf: dev.id)
        XCTAssertEqual(store.shelfID(for: editorDirty), dev.id)

        // Moving to another shelf removes prior membership cleanly
        store.assign(signature: editorDirty, toShelf: review.id)
        XCTAssertEqual(store.shelf(id: dev.id)?.windowSignatures.count, 0)
        XCTAssertEqual(store.shelf(id: review.id)?.windowSignatures.count, 1)
        XCTAssertEqual(store.shelfID(for: editorClean), review.id)

        store.unassign(signature: editorClean)
        XCTAssertNil(store.shelfID(for: editorClean))
    }

    func testPersistenceRoundTripIncludesAppStatesAndPins() {
        let store = ShelfStore(storageURL: storageURL, seedDefaultsIfMissing: false)
        let shelf = store.createShelf(name: "Launch")
        let sig = WindowSignature(
            bundleIdentifier: "com.apple.Safari",
            title: "Release Checklist",
            documentPath: "/tmp/checklist.html"
        )
        store.assign(signature: sig, toShelf: shelf.id)
        store.setShelfCollapsed(id: shelf.id, isCollapsed: true)
        store.setShelfHidden(id: shelf.id, isHidden: true)
        _ = store.toggleAppCollapsed(bundleIdentifier: "com.apple.mail")
        store.setAppHidden(bundleIdentifier: "com.tinyspeck.slackmacgap", isHidden: true)
        _ = store.togglePinned(signature: sig)

        let reloaded = ShelfStore(storageURL: storageURL, seedDefaultsIfMissing: false)
        XCTAssertEqual(reloaded.shelves.count, 1)
        XCTAssertEqual(reloaded.shelf(id: shelf.id)?.isCollapsed, true)
        XCTAssertEqual(reloaded.shelf(id: shelf.id)?.isHiddenGroup, true)
        XCTAssertEqual(reloaded.shelfID(for: sig), shelf.id)
        XCTAssertTrue(reloaded.isAppCollapsed(bundleIdentifier: "com.apple.mail"))
        XCTAssertTrue(reloaded.isAppHidden(bundleIdentifier: "com.tinyspeck.slackmacgap"))
        XCTAssertTrue(reloaded.isPinned(signature: sig))
    }

    func testWindowAliasPersistenceAndClearing() {
        let store = ShelfStore(storageURL: storageURL, seedDefaultsIfMissing: false)
        let sig = WindowSignature(
            bundleIdentifier: "com.google.antigravity",
            title: "Workspace — main",
            documentPath: nil
        )

        XCTAssertNil(store.customName(for: sig))

        store.setCustomName("  Backend API  ", for: sig)
        XCTAssertEqual(store.customName(for: sig), "Backend API")

        let reloaded = ShelfStore(storageURL: storageURL, seedDefaultsIfMissing: false)
        XCTAssertEqual(reloaded.customName(for: sig), "Backend API")

        reloaded.setCustomName("Frontend UI", for: sig)
        XCTAssertEqual(reloaded.customName(for: sig), "Frontend UI")

        reloaded.setCustomName("   ", for: sig)
        XCTAssertNil(reloaded.customName(for: sig))

        let afterClear = ShelfStore(storageURL: storageURL, seedDefaultsIfMissing: false)
        XCTAssertNil(afterClear.customName(for: sig))

        afterClear.setCustomName("Temp Name", for: sig)
        afterClear.removeCustomName(for: sig)
        XCTAssertNil(afterClear.customName(for: sig))
    }

    func testLegacySnapshotWithoutWindowAliasesDecodesSafely() throws {
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let shelfID = UUID()
        let legacyJSON = """
        {
          "version": 1,
          "shelves": [
            {
              "id": "\(shelfID.uuidString)",
              "name": "Existing Work",
              "colorHex": "#4F7DF3",
              "iconName": "laptopcomputer",
              "isCollapsed": false,
              "isHiddenGroup": false,
              "sortOrder": 0,
              "windowSignatures": []
            }
          ],
          "collapsedAppBundleIDs": [],
          "hiddenAppBundleIDs": [],
          "pinnedWindowKeys": []
        }
        """
        try Data(legacyJSON.utf8).write(to: storageURL)

        let store = ShelfStore(storageURL: storageURL, seedDefaultsIfMissing: true)
        XCTAssertEqual(store.shelves.count, 1)
        XCTAssertEqual(store.shelves[0].id, shelfID)
        XCTAssertEqual(store.shelves[0].name, "Existing Work")
        XCTAssertTrue(store.windowAliases.isEmpty)
    }

    func testWindowFilterMatchesCustomNameTitleAndAppName() {
        let item = WindowFilterItem(
            title: "PaneShelf — WindowMonitor.swift",
            customName: "Mac App Refactor",
            appName: "Antigravity IDE",
            bundleIdentifier: "com.google.antigravity",
            subtitle: "Antigravity IDE · PaneShelf",
            shelfName: "Work"
        )

        XCTAssertTrue(WindowFilter.matches(item: item, query: "refactor"))
        XCTAssertTrue(WindowFilter.matches(item: item, query: "mac refactor"))
        XCTAssertTrue(WindowFilter.matches(item: item, query: "WindowMonitor"))
        XCTAssertTrue(WindowFilter.matches(item: item, query: "antigravity work"))
        XCTAssertFalse(WindowFilter.matches(item: item, query: "safari"))
    }
}
