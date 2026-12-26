import XCTest
@testable import PaneShelfCore

final class HotKeyShortcutTests: XCTestCase {
    func testDefaultToggleSidebar() {
        let shortcut = HotKeyShortcut.defaultToggleSidebar
        XCTAssertEqual(shortcut.keyCode, 1)
        XCTAssertEqual(shortcut.modifiers, .option)
        XCTAssertEqual(shortcut.displayString, "⌥S")
        XCTAssertEqual(shortcut.menuKeyEquivalent, "s")
        XCTAssertTrue(shortcut.isValid)
    }

    func testModifierOrdering() {
        let modifiers: HotKeyModifiers = [.command, .shift, .option, .control]
        let shortcut = HotKeyShortcut(keyCode: 40, modifiers: modifiers) // K
        XCTAssertEqual(shortcut.displayString, "⌃⌥⇧⌘K")
        XCTAssertEqual(shortcut.menuKeyEquivalent, "k")
        XCTAssertTrue(shortcut.isValid)
    }

    func testValidation() {
        XCTAssertFalse(HotKeyShortcut(keyCode: 1, modifiers: []).isValid)
        XCTAssertFalse(HotKeyShortcut(keyCode: 1, modifiers: .shift).isValid)
        XCTAssertFalse(HotKeyShortcut(keyCode: 55, modifiers: .command).isValid) // Left Command
        XCTAssertFalse(HotKeyShortcut(keyCode: 58, modifiers: .option).isValid) // Left Option

        XCTAssertTrue(HotKeyShortcut(keyCode: 1, modifiers: .command).isValid)
        XCTAssertTrue(HotKeyShortcut(keyCode: 1, modifiers: .option).isValid)
        XCTAssertTrue(HotKeyShortcut(keyCode: 1, modifiers: .control).isValid)
        XCTAssertTrue(HotKeyShortcut(keyCode: 122, modifiers: []).isValid) // F1
    }

    func testCodableRoundTrip() throws {
        let original = HotKeyShortcut(keyCode: 49, modifiers: [.control, .option]) // Space
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(HotKeyShortcut.self, from: data)
        XCTAssertEqual(decoded, original)
        XCTAssertEqual(decoded.displayString, "⌃⌥Space")
        XCTAssertEqual(decoded.menuKeyEquivalent, " ")
    }

    func testSidebarTriggerPolicy() {
        let shortcut = HotKeyShortcut.defaultToggleSidebar

        XCTAssertTrue(SidebarTriggerPolicy.canDisableEdgeHover(toggleShortcut: shortcut))
        XCTAssertFalse(SidebarTriggerPolicy.canDisableEdgeHover(toggleShortcut: nil))

        XCTAssertTrue(SidebarTriggerPolicy.canClearToggleShortcut(edgeHoverEnabled: true))
        XCTAssertFalse(SidebarTriggerPolicy.canClearToggleShortcut(edgeHoverEnabled: false))

        let bothDisabled = SidebarTriggerPolicy.normalized(edgeHoverEnabled: false, toggleShortcut: nil)
        XCTAssertTrue(bothDisabled.edgeHoverEnabled)
        XCTAssertNil(bothDisabled.toggleShortcut)

        let invalidOnly = SidebarTriggerPolicy.normalized(
            edgeHoverEnabled: false,
            toggleShortcut: HotKeyShortcut(keyCode: 1, modifiers: [])
        )
        XCTAssertTrue(invalidOnly.edgeHoverEnabled)
        XCTAssertNil(invalidOnly.toggleShortcut)

        let shortcutOnly = SidebarTriggerPolicy.normalized(edgeHoverEnabled: false, toggleShortcut: shortcut)
        XCTAssertFalse(shortcutOnly.edgeHoverEnabled)
        XCTAssertEqual(shortcutOnly.toggleShortcut, shortcut)
    }
}
