import AppKit
import ApplicationServices
import PaneShelfCore

@MainActor
enum WindowActions {
    static func focus(_ window: LiveWindow) {
        let app = NSRunningApplication(processIdentifier: window.pid)
        let appElement = AXUIElementCreateApplication(window.pid)
        AXUIElementSetMessagingTimeout(appElement, 0.5)
        if window.isAppHidden {
            app?.unhide()
        }
        if window.isMinimized {
            AccessibilityBridge.setBoolAttribute(window.axElement, kAXMinimizedAttribute, value: false)
        }
        AccessibilityBridge.setBoolAttribute(appElement, kAXFrontmostAttribute, value: true)
        AccessibilityBridge.performAction(window.axElement, kAXRaiseAction)
        AccessibilityBridge.setBoolAttribute(window.axElement, kAXMainAttribute, value: true)
        AccessibilityBridge.setBoolAttribute(window.axElement, kAXFocusedAttribute, value: true)
        _ = app?.activate()
    }

    static func setMinimized(_ window: LiveWindow, minimized: Bool) {
        if !minimized && window.isAppHidden {
            NSRunningApplication(processIdentifier: window.pid)?.unhide()
        }
        AccessibilityBridge.setBoolAttribute(window.axElement, kAXMinimizedAttribute, value: minimized)
    }

    static func toggleMinimized(_ window: LiveWindow) {
        if window.isEffectivelyHidden {
            focus(window)
        } else {
            setMinimized(window, minimized: true)
        }
    }

    static func close(_ window: LiveWindow) {
        guard let closeButton = AccessibilityBridge.copyElementAttribute(
            window.axElement,
            kAXCloseButtonAttribute
        ) else {
            return
        }
        AccessibilityBridge.performAction(closeButton, kAXPressAction)
    }

    static func hideWindows(_ windows: [LiveWindow]) {
        for window in windows where !window.isMinimized {
            setMinimized(window, minimized: true)
        }
    }

    static func restoreWindows(_ windows: [LiveWindow]) {
        for window in windows {
            if window.isAppHidden {
                NSRunningApplication(processIdentifier: window.pid)?.unhide()
            }
            if window.isMinimized {
                setMinimized(window, minimized: false)
            }
            AccessibilityBridge.performAction(window.axElement, kAXRaiseAction)
        }
    }

    /// Applies an Accessibility frame using a 3-step position -> size -> position update
    /// while temporarily disabling AXEnhancedUserInterface for reliable cross-monitor resizing.
    static func setFrame(_ window: LiveWindow, axRect: ScreenRect) {
        let appElement = AXUIElementCreateApplication(window.pid)
        AXUIElementSetMessagingTimeout(appElement, 0.5)
        let enhancedAttr = "AXEnhancedUserInterface"
        let wasEnhanced = AccessibilityBridge.copyBoolAttribute(appElement, enhancedAttr) ?? false

        if wasEnhanced {
            AccessibilityBridge.setBoolAttribute(appElement, enhancedAttr, value: false)
        }
        defer {
            if wasEnhanced {
                AccessibilityBridge.setBoolAttribute(appElement, enhancedAttr, value: true)
            }
        }

        if window.isAppHidden {
            NSRunningApplication(processIdentifier: window.pid)?.unhide()
        }
        if window.isMinimized {
            AccessibilityBridge.setBoolAttribute(window.axElement, kAXMinimizedAttribute, value: false)
        }

        let targetOrigin = ScreenGeometryBridge.toCGPoint(axRect.origin)
        let targetSize = ScreenGeometryBridge.toCGSize(axRect.size)

        AccessibilityBridge.setPointAttribute(window.axElement, kAXPositionAttribute, value: targetOrigin)
        AccessibilityBridge.setSizeAttribute(window.axElement, kAXSizeAttribute, value: targetSize)
        AccessibilityBridge.setPointAttribute(window.axElement, kAXPositionAttribute, value: targetOrigin)
    }

    static func tile(
        _ window: LiveWindow,
        position: TilePosition,
        settings: AppSettings,
        sidebarScreen: NSScreen?
    ) {
        guard let targetScreen = ScreenGeometryBridge.screen(containing: window.frame)
            ?? sidebarScreen
            ?? ScreenGeometryBridge.targetScreen(for: settings.displayTargeting) else {
            return
        }

        let usable = usableFrame(for: targetScreen, settings: settings, sidebarScreen: sidebarScreen)
        let rect = TilingEngine.frame(for: position, in: usable, gap: settings.windowGap)
        setFrame(window, axRect: rect)
        focus(window)
    }

    static func tileGroup(
        _ windows: [LiveWindow],
        layout: GroupTileLayout,
        settings: AppSettings,
        sidebarScreen: NSScreen?
    ) {
        let activeWindows = windows.filter { !$0.isMinimized }
        let list = activeWindows.isEmpty ? windows : activeWindows
        guard let anchorWindow = list.first else { return }

        guard let targetScreen = ScreenGeometryBridge.screen(containing: anchorWindow.frame)
            ?? sidebarScreen
            ?? ScreenGeometryBridge.targetScreen(for: settings.displayTargeting) else {
            return
        }

        let usable = usableFrame(for: targetScreen, settings: settings, sidebarScreen: sidebarScreen)
        let frames = TilingEngine.groupFrames(
            count: list.count,
            layout: layout,
            in: usable,
            gap: settings.windowGap
        )

        for (window, rect) in zip(list, frames) {
            setFrame(window, axRect: rect)
        }
        if let first = list.first {
            focus(first)
        }
    }

    private static func usableFrame(
        for screen: NSScreen,
        settings: AppSettings,
        sidebarScreen: NSScreen?
    ) -> ScreenRect {
        let reservesSpace = settings.presentationMode == .lockedVisible &&
            sidebarScreen != nil &&
            screen == sidebarScreen

        return CoordinateConverter.usableAccessibilityFrame(
            screenVisibleAppKitFrame: ScreenGeometryBridge.toScreenRect(screen.visibleFrame),
            primaryScreenHeight: ScreenGeometryBridge.primaryScreenHeight,
            sidebarEdge: settings.sidebarEdge,
            sidebarWidth: settings.sidebarWidth,
            reservesSidebarSpace: reservesSpace,
            outerPadding: 0
        )
    }
}
