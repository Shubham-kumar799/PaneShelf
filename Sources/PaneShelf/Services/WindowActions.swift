import AppKit
import ApplicationServices
import PaneShelfCore

enum WindowMinimizeOutcome {
    case minimized
    case restored
    case hidApp
    case needsCurrentSpace
    case failed
}

@MainActor
enum WindowActions {
    static func focus(_ window: LiveWindow) {
        let app = NSRunningApplication(processIdentifier: window.pid)
        let appElement = AXUIElementCreateApplication(window.pid)
        AXUIElementSetMessagingTimeout(appElement, 0.5)
        if window.isAppHidden {
            app?.unhide()
        }
        if window.isMinimized, let axElement = window.axElement {
            AccessibilityBridge.setBoolAttribute(axElement, kAXMinimizedAttribute, value: false)
        }

        var skyLightFocused = false
        if let wid = window.cgWindowID {
            skyLightFocused = SkyLightBridge.focusWindow(pid: window.pid, windowID: wid)
        }

        if let axElement = window.axElement {
            AccessibilityBridge.setBoolAttribute(appElement, kAXFrontmostAttribute, value: true)
            AccessibilityBridge.performAction(axElement, kAXRaiseAction)
            AccessibilityBridge.setBoolAttribute(axElement, kAXMainAttribute, value: true)
            AccessibilityBridge.setBoolAttribute(axElement, kAXFocusedAttribute, value: true)
        }

        if !skyLightFocused {
            _ = app?.activate()
        }
    }

    @discardableResult
    static func setMinimized(
        _ window: LiveWindow,
        minimized: Bool,
        allowAppHideFallback: Bool = false
    ) -> WindowMinimizeOutcome {
        if !minimized {
            focus(window)
            return .restored
        }

        if let axElement = window.axElement {
            AXUIElementSetMessagingTimeout(axElement, 0.5)

            // macOS forbids AXMinimized on native full-screen windows; hide the app instead.
            if AccessibilityBridge.copyBoolAttribute(axElement, "AXFullScreen") == true {
                let hid = NSRunningApplication(processIdentifier: window.pid)?.hide() ?? false
                return hid ? .hidApp : .failed
            }

            if AccessibilityBridge.setBoolAttribute(axElement, kAXMinimizedAttribute, value: true) {
                return .minimized
            }

            if let minButton = AccessibilityBridge.copyElementAttribute(axElement, kAXMinimizeButtonAttribute),
               AccessibilityBridge.performAction(minButton, kAXPressAction) {
                return .minimized
            }

            if !window.isOnCurrentSpace {
                if allowAppHideFallback, NSRunningApplication(processIdentifier: window.pid)?.hide() == true {
                    return .hidApp
                }
                return .needsCurrentSpace
            }

            if allowAppHideFallback, NSRunningApplication(processIdentifier: window.pid)?.hide() == true {
                return .hidApp
            }
            return .failed
        }

        if allowAppHideFallback, NSRunningApplication(processIdentifier: window.pid)?.hide() == true {
            return .hidApp
        }
        return .needsCurrentSpace
    }

    @discardableResult
    static func toggleMinimized(
        _ window: LiveWindow,
        allowAppHideFallback: Bool = false
    ) -> WindowMinimizeOutcome {
        if window.isEffectivelyHidden {
            focus(window)
            return .restored
        } else {
            return setMinimized(window, minimized: true, allowAppHideFallback: allowAppHideFallback)
        }
    }

    static func close(_ window: LiveWindow) {
        guard let axElement = window.axElement,
              let closeButton = AccessibilityBridge.copyElementAttribute(
                  axElement,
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
            if let axElement = window.axElement {
                AccessibilityBridge.performAction(axElement, kAXRaiseAction)
            }
        }
    }

    /// Applies an Accessibility frame using a 3-step position -> size -> position update
    /// while temporarily disabling AXEnhancedUserInterface for reliable cross-monitor resizing.
    static func setFrame(_ window: LiveWindow, axRect: ScreenRect) {
        guard let axElement = window.axElement else { return }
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
            AccessibilityBridge.setBoolAttribute(axElement, kAXMinimizedAttribute, value: false)
        }

        let targetOrigin = ScreenGeometryBridge.toCGPoint(axRect.origin)
        let targetSize = ScreenGeometryBridge.toCGSize(axRect.size)

        AccessibilityBridge.setPointAttribute(axElement, kAXPositionAttribute, value: targetOrigin)
        AccessibilityBridge.setSizeAttribute(axElement, kAXSizeAttribute, value: targetSize)
        AccessibilityBridge.setPointAttribute(axElement, kAXPositionAttribute, value: targetOrigin)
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
