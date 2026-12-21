import AppKit
import PaneShelfCore

enum ScreenGeometryBridge {
    static func toScreenRect(_ rect: CGRect) -> ScreenRect {
        ScreenRect(
            x: Double(rect.origin.x),
            y: Double(rect.origin.y),
            width: Double(rect.size.width),
            height: Double(rect.size.height)
        )
    }

    static func toCGRect(_ rect: ScreenRect) -> CGRect {
        CGRect(
            x: rect.origin.x,
            y: rect.origin.y,
            width: rect.size.width,
            height: rect.size.height
        )
    }

    static func toCGPoint(_ point: ScreenPoint) -> CGPoint {
        CGPoint(x: point.x, y: point.y)
    }

    static func toCGSize(_ size: ScreenSize) -> CGSize {
        CGSize(width: size.width, height: size.height)
    }

    /// Primary display height (origin 0,0 in AppKit). Never use NSScreen.main for AX flipping.
    static var primaryScreenHeight: Double {
        if let primary = NSScreen.screens.first(where: { $0.frame.origin == .zero }) {
            return Double(primary.frame.height)
        }
        return Double(NSScreen.screens.first?.frame.height ?? 900)
    }

    static func targetScreen(for targeting: DisplayTargetingMode) -> NSScreen? {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return nil }

        switch targeting {
        case .primary:
            return screens.first(where: { $0.frame.origin == .zero }) ?? screens[0]
        case .cursor:
            let mouse = NSEvent.mouseLocation
            if let hit = screens.first(where: { $0.frame.contains(mouse) }) {
                return hit
            }
            return screens.first(where: { $0.frame.origin == .zero }) ?? screens[0]
        }
    }

    static func screen(containing axRect: ScreenRect) -> NSScreen? {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return nil }
        let primaryHeight = primaryScreenHeight
        let appKitRect = CoordinateConverter.accessibilityToAppKit(
            rect: axRect,
            primaryScreenHeight: primaryHeight
        )
        let center = CGPoint(x: appKitRect.midX, y: appKitRect.midY)
        if let direct = screens.first(where: { $0.frame.contains(center) }) {
            return direct
        }

        let targetCG = toCGRect(appKitRect)
        var bestScreen: NSScreen?
        var bestArea: CGFloat = 0
        for screen in screens {
            let intersection = screen.frame.intersection(targetCG)
            if !intersection.isNull {
                let area = intersection.width * intersection.height
                if area > bestArea {
                    bestArea = area
                    bestScreen = screen
                }
            }
        }
        return bestScreen ?? screens.first(where: { $0.frame.origin == .zero }) ?? screens[0]
    }
}
