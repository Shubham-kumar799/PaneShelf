import Foundation

public struct ScreenPoint: Equatable, Hashable, Codable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public static let zero = ScreenPoint(x: 0, y: 0)
}

public struct ScreenSize: Equatable, Hashable, Codable, Sendable {
    public var width: Double
    public var height: Double

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }

    public static let zero = ScreenSize(width: 0, height: 0)
}

public struct ScreenRect: Equatable, Hashable, Codable, Sendable {
    public var origin: ScreenPoint
    public var size: ScreenSize

    public init(origin: ScreenPoint, size: ScreenSize) {
        self.origin = origin
        self.size = size
    }

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.origin = ScreenPoint(x: x, y: y)
        self.size = ScreenSize(width: width, height: height)
    }

    public static let zero = ScreenRect(origin: .zero, size: .zero)

    public var x: Double {
        get { origin.x }
        set { origin.x = newValue }
    }

    public var y: Double {
        get { origin.y }
        set { origin.y = newValue }
    }

    public var width: Double {
        get { size.width }
        set { size.width = newValue }
    }

    public var height: Double {
        get { size.height }
        set { size.height = newValue }
    }

    public var minX: Double { origin.x }
    public var maxX: Double { origin.x + size.width }
    public var minY: Double { origin.y }
    public var maxY: Double { origin.y + size.height }
    public var midX: Double { origin.x + size.width / 2.0 }
    public var midY: Double { origin.y + size.height / 2.0 }
    public var isEmpty: Bool { size.width <= 0 || size.height <= 0 }

    public func insetBy(dx: Double, dy: Double) -> ScreenRect {
        let newWidth = max(0, size.width - dx * 2.0)
        let newHeight = max(0, size.height - dy * 2.0)
        return ScreenRect(
            x: origin.x + dx,
            y: origin.y + dy,
            width: newWidth,
            height: newHeight
        )
    }

    public func contains(_ point: ScreenPoint) -> Bool {
        point.x >= minX && point.x <= maxX && point.y >= minY && point.y <= maxY
    }

    public func rounded() -> ScreenRect {
        ScreenRect(
            x: origin.x.rounded(),
            y: origin.y.rounded(),
            width: size.width.rounded(),
            height: size.height.rounded()
        )
    }
}

public enum SidebarEdge: String, CaseIterable, Codable, Sendable, Identifiable {
    case left
    case right

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .left: return "Left"
        case .right: return "Right"
        }
    }
}

public enum SidebarPresentationMode: String, CaseIterable, Codable, Sendable, Identifiable {
    case lockedVisible
    case autoHide

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .lockedVisible: return "Locked Visible"
        case .autoHide: return "Auto-Hide"
        }
    }
}

public enum DisplayTargetingMode: String, CaseIterable, Codable, Sendable, Identifiable {
    case primary
    case cursor

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .primary: return "Primary Display"
        case .cursor: return "Follow Cursor"
        }
    }
}

/// Converts between AppKit screen coordinates (bottom-left origin, Y increases upward)
/// and Accessibility API coordinates (top-left origin of primary display, Y increases downward).
public struct CoordinateConverter: Sendable {
    public init() {}

    public static func appKitToAccessibility(
        rect: ScreenRect,
        primaryScreenHeight: Double
    ) -> ScreenRect {
        let axY = primaryScreenHeight - (rect.origin.y + rect.size.height)
        return ScreenRect(
            x: rect.origin.x,
            y: axY,
            width: rect.size.width,
            height: rect.size.height
        )
    }

    public static func accessibilityToAppKit(
        rect: ScreenRect,
        primaryScreenHeight: Double
    ) -> ScreenRect {
        let appKitY = primaryScreenHeight - (rect.origin.y + rect.size.height)
        return ScreenRect(
            x: rect.origin.x,
            y: appKitY,
            width: rect.size.width,
            height: rect.size.height
        )
    }

    public static func appKitToAccessibility(
        point: ScreenPoint,
        primaryScreenHeight: Double
    ) -> ScreenPoint {
        ScreenPoint(x: point.x, y: primaryScreenHeight - point.y)
    }

    /// Computes the usable desktop frame in Accessibility coordinates after reserving
    /// optional sidebar space and applying outer padding.
    public static func usableAccessibilityFrame(
        screenVisibleAppKitFrame: ScreenRect,
        primaryScreenHeight: Double,
        sidebarEdge: SidebarEdge,
        sidebarWidth: Double,
        reservesSidebarSpace: Bool,
        outerPadding: Double = 0
    ) -> ScreenRect {
        var frame = appKitToAccessibility(
            rect: screenVisibleAppKitFrame,
            primaryScreenHeight: primaryScreenHeight
        )

        if reservesSidebarSpace && sidebarWidth > 0 {
            let reserved = min(sidebarWidth, max(0, frame.width - 100))
            switch sidebarEdge {
            case .left:
                frame.origin.x += reserved
                frame.size.width -= reserved
            case .right:
                frame.size.width -= reserved
            }
        }

        if outerPadding > 0 {
            frame.origin.x += outerPadding
            frame.origin.y += outerPadding
            frame.size.width -= outerPadding * 2.0
            frame.size.height -= outerPadding * 2.0
        }

        frame.size.width = max(100, frame.size.width)
        frame.size.height = max(100, frame.size.height)
        return frame
    }
}
