import Foundation

public struct HotKeyModifiers: OptionSet, Codable, Hashable, Sendable {
    public let rawValue: UInt8

    public init(rawValue: UInt8) {
        self.rawValue = rawValue
    }

    public static let command = HotKeyModifiers(rawValue: 1 << 0)
    public static let option = HotKeyModifiers(rawValue: 1 << 1)
    public static let control = HotKeyModifiers(rawValue: 1 << 2)
    public static let shift = HotKeyModifiers(rawValue: 1 << 3)

    public var hasPrimaryModifier: Bool {
        !intersection([.command, .option, .control]).isEmpty
    }

    public var symbolString: String {
        var result = ""
        if contains(.control) { result += "⌃" }
        if contains(.option) { result += "⌥" }
        if contains(.shift) { result += "⇧" }
        if contains(.command) { result += "⌘" }
        return result
    }
}

public struct HotKeyShortcut: Equatable, Hashable, Codable, Sendable {
    public var keyCode: UInt16
    public var modifiers: HotKeyModifiers

    public init(keyCode: UInt16, modifiers: HotKeyModifiers) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    /// Default toggle shortcut: Option + S (`kVK_ANSI_S == 1`).
    public static let defaultToggleSidebar = HotKeyShortcut(keyCode: 1, modifiers: .option)

    public static func isModifierKeyCode(_ keyCode: UInt16) -> Bool {
        switch keyCode {
        case 54, 55, 56, 57, 58, 59, 60, 61, 62, 63:
            return true
        default:
            return false
        }
    }

    public static func isFunctionKeyCode(_ keyCode: UInt16) -> Bool {
        switch keyCode {
        case 122, 120, 99, 118, 96, 97, 98, 100, 101, 109,
             103, 111, 105, 107, 113, 106, 64, 79, 80, 90:
            return true
        default:
            return false
        }
    }

    public var isValid: Bool {
        !Self.isModifierKeyCode(keyCode) && (modifiers.hasPrimaryModifier || Self.isFunctionKeyCode(keyCode))
    }

    public var keyDisplayName: String {
        if let name = Self.keyDisplayNames[keyCode] {
            return name
        }
        return "Key(\(keyCode))"
    }

    public var displayString: String {
        modifiers.symbolString + keyDisplayName
    }

    public var menuKeyEquivalent: String {
        Self.menuKeyEquivalents[keyCode] ?? ""
    }

    private static let keyDisplayNames: [UInt16: String] = [
        // Letters
        0: "A", 11: "B", 8: "C", 2: "D", 14: "E", 3: "F", 5: "G", 4: "H",
        34: "I", 38: "J", 40: "K", 37: "L", 46: "M", 45: "N", 31: "O", 35: "P",
        12: "Q", 15: "R", 1: "S", 17: "T", 32: "U", 9: "V", 13: "W", 7: "X",
        16: "Y", 6: "Z",
        // Digits
        29: "0", 18: "1", 19: "2", 20: "3", 21: "4", 23: "5", 22: "6", 26: "7",
        28: "8", 25: "9",
        // Punctuation
        27: "-", 24: "=", 33: "[", 30: "]", 42: "\\", 41: ";", 39: "'",
        43: ",", 47: ".", 44: "/", 50: "`",
        // Special keys
        49: "Space", 36: "↩", 76: "↩", 48: "⇥", 51: "⌫", 117: "⌦", 53: "⎋",
        126: "↑", 125: "↓", 123: "←", 124: "→",
        // Function keys
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6",
        98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
        105: "F13", 107: "F14", 113: "F15", 106: "F16", 64: "F17",
        79: "F18", 80: "F19", 90: "F20"
    ]

    private static let menuKeyEquivalents: [UInt16: String] = [
        // Letters
        0: "a", 11: "b", 8: "c", 2: "d", 14: "e", 3: "f", 5: "g", 4: "h",
        34: "i", 38: "j", 40: "k", 37: "l", 46: "m", 45: "n", 31: "o", 35: "p",
        12: "q", 15: "r", 1: "s", 17: "t", 32: "u", 9: "v", 13: "w", 7: "x",
        16: "y", 6: "z",
        // Digits
        29: "0", 18: "1", 19: "2", 20: "3", 21: "4", 23: "5", 22: "6", 26: "7",
        28: "8", 25: "9",
        // Punctuation
        27: "-", 24: "=", 33: "[", 30: "]", 42: "\\", 41: ";", 39: "'",
        43: ",", 47: ".", 44: "/", 50: "`",
        // Space
        49: " "
    ]
}

public enum SidebarTriggerPolicy {
    public static func canDisableEdgeHover(toggleShortcut: HotKeyShortcut?) -> Bool {
        toggleShortcut != nil
    }

    public static func canClearToggleShortcut(edgeHoverEnabled: Bool) -> Bool {
        edgeHoverEnabled
    }

    public static func normalized(
        edgeHoverEnabled: Bool,
        toggleShortcut: HotKeyShortcut?
    ) -> (edgeHoverEnabled: Bool, toggleShortcut: HotKeyShortcut?) {
        let validShortcut = toggleShortcut.flatMap { $0.isValid ? $0 : nil }
        if !edgeHoverEnabled && validShortcut == nil {
            return (true, nil)
        }
        return (edgeHoverEnabled, validShortcut)
    }
}
