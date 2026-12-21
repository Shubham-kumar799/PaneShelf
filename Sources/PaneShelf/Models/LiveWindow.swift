import AppKit
import ApplicationServices
import PaneShelfCore

struct LiveWindow: Identifiable, Equatable {
    let id: String
    let pid: pid_t
    let cgWindowID: CGWindowID?
    let appName: String
    let bundleIdentifier: String
    let title: String
    let documentPath: String?
    let frame: ScreenRect
    let isMinimized: Bool
    let isAppHidden: Bool
    let isFocused: Bool
    let isOnCurrentSpace: Bool
    let spaceLabel: String?
    let hasKnownTitle: Bool
    let signature: WindowSignature
    let axElement: AXUIElement?

    var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? appName : trimmed
    }

    var subtitle: String? {
        if let documentPath, !documentPath.isEmpty {
            return (documentPath as NSString).abbreviatingWithTildeInPath
        }
        return nil
    }

    var isEffectivelyHidden: Bool {
        isMinimized || isAppHidden
    }

    static func == (lhs: LiveWindow, rhs: LiveWindow) -> Bool {
        lhs.id == rhs.id &&
        lhs.pid == rhs.pid &&
        lhs.cgWindowID == rhs.cgWindowID &&
        lhs.appName == rhs.appName &&
        lhs.bundleIdentifier == rhs.bundleIdentifier &&
        lhs.title == rhs.title &&
        lhs.documentPath == rhs.documentPath &&
        lhs.frame == rhs.frame &&
        lhs.isMinimized == rhs.isMinimized &&
        lhs.isAppHidden == rhs.isAppHidden &&
        lhs.isFocused == rhs.isFocused &&
        lhs.isOnCurrentSpace == rhs.isOnCurrentSpace &&
        lhs.spaceLabel == rhs.spaceLabel &&
        lhs.hasKnownTitle == rhs.hasKnownTitle &&
        lhs.signature == rhs.signature
    }
}
