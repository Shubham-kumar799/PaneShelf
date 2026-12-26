import AppKit
import ApplicationServices
import os
import PaneShelfCore

private struct SendableAXElement: @unchecked Sendable {
    let element: AXUIElement
}

private struct FocusRequest: Sendable {
    let pid: pid_t
    let windowID: CGWindowID?
    let axElement: SendableAXElement?
    let windowTitle: String
    let isAppHidden: Bool
    let isOnCurrentSpace: Bool
    let targetSpaceID: UInt64?
    let originSpaceID: UInt64?
    let originFrontPID: pid_t?
}

@MainActor
enum WindowActions {
    private static let focusQueue = DispatchQueue(label: "com.paneshelf.window-focus", qos: .userInteractive)
    private static let generationLock = OSAllocatedUnfairLock<UInt64>(initialState: 0)

    private nonisolated static func nextGeneration() -> UInt64 {
        generationLock.withLock { value in
            value &+= 1
            return value
        }
    }

    private nonisolated static func isCurrentGeneration(_ generation: UInt64) -> Bool {
        generationLock.withLock { $0 == generation }
    }

    static func focus(_ window: LiveWindow) {
        let generation = nextGeneration()
        let originSpaceID = SkyLightBridge.activeSpaceID()
        let originFrontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier

        let request = FocusRequest(
            pid: window.pid,
            windowID: window.cgWindowID,
            axElement: window.axElement.map { SendableAXElement(element: $0) },
            windowTitle: window.title.trimmingCharacters(in: .whitespacesAndNewlines),
            isAppHidden: window.isAppHidden,
            isOnCurrentSpace: window.isOnCurrentSpace,
            targetSpaceID: window.spaceID,
            originSpaceID: originSpaceID,
            originFrontPID: originFrontPID
        )

        focusQueue.async {
            performFocus(request, generation: generation)
        }
    }

    static func close(_ window: LiveWindow) {
        let pid = window.pid
        let wid = window.cgWindowID
        let initialAX = window.axElement.map { SendableAXElement(element: $0) }

        focusQueue.async {
            var targetAX = initialAX?.element
            if targetAX == nil, let wid {
                targetAX = resolveLiveAXElement(pid: pid, windowID: wid)
            }
            guard let axElement = targetAX else { return }
            AXUIElementSetMessagingTimeout(axElement, 0.5)
            guard let closeButton = AccessibilityBridge.copyElementAttribute(
                axElement,
                kAXCloseButtonAttribute
            ) else {
                return
            }
            AccessibilityBridge.performAction(closeButton, kAXPressAction)
        }
    }

    // MARK: - Focus Pipeline

    private nonisolated static func performFocus(_ request: FocusRequest, generation: UInt64) {
        guard isCurrentGeneration(generation) else { return }

        let app = NSRunningApplication(processIdentifier: request.pid)
        let appElement = AXUIElementCreateApplication(request.pid)
        AXUIElementSetMessagingTimeout(appElement, 0.5)

        if request.isAppHidden {
            app?.unhide()
        }

        // 1. SkyLight window fronting (triggers native Space switch when on another Desktop/Full-Screen Space).
        var skyLightFocused = false
        if let wid = request.windowID {
            skyLightFocused = SkyLightBridge.focusWindow(pid: request.pid, windowID: wid)
        }

        guard isCurrentGeneration(generation) else { return }

        // 2. Resolve/heal AXUIElement and assert kAXMain + kAXRaise + kAXFocused.
        var liveAX = request.axElement?.element
        if let ax = liveAX {
            AXUIElementSetMessagingTimeout(ax, 0.5)
            let raiseErr = AXUIElementPerformAction(ax, kAXRaiseAction as CFString)
            if raiseErr == .invalidUIElement, let wid = request.windowID {
                liveAX = resolveLiveAXElement(pid: request.pid, windowID: wid)
            }
        } else if let wid = request.windowID {
            liveAX = resolveLiveAXElement(pid: request.pid, windowID: wid)
        }

        if let ax = liveAX {
            AXUIElementSetMessagingTimeout(ax, 0.5)
            AccessibilityBridge.setBoolAttribute(ax, kAXMainAttribute, value: true)
            AccessibilityBridge.performAction(ax, kAXRaiseAction)
            AccessibilityBridge.setBoolAttribute(ax, kAXFocusedAttribute, value: true)
        }

        // 3. Cross-Space repair: keep the origin Space remembering the previous front app.
        if !request.isOnCurrentSpace,
           let originSpaceID = request.originSpaceID,
           let originFrontPID = request.originFrontPID,
           originFrontPID != request.pid {
            SkyLightBridge.setSpaceFrontPSN(spaceID: originSpaceID, pid: originFrontPID)
        }

        // 4. Fallback if SkyLight could not front the process/window.
        if !skyLightFocused {
            _ = app?.activate()
            AccessibilityBridge.setBoolAttribute(appElement, kAXFrontmostAttribute, value: true)
        }

        // 5. Post-focus verification after 180ms to handle Space-switch misses & stubborn Electron/Safari windows.
        let retainedAX = liveAX.map { SendableAXElement(element: $0) }
        focusQueue.asyncAfter(deadline: .now() + .milliseconds(180)) {
            guard isCurrentGeneration(generation) else { return }
            verifyAndRetryFocus(request, axElement: retainedAX?.element)
        }
    }

    private nonisolated static func verifyAndRetryFocus(_ request: FocusRequest, axElement: AXUIElement?) {
        let appElement = AXUIElementCreateApplication(request.pid)
        AXUIElementSetMessagingTimeout(appElement, 0.4)

        if !request.isOnCurrentSpace, let targetSpaceID = request.targetSpaceID {
            let activeSpaces = SkyLightBridge.activeSpaceIDs()
            if !activeSpaces.contains(targetSpaceID) {
                // Fallback: press the unique matching item in the app's AX "Window" menu.
                if !request.windowTitle.isEmpty {
                    _ = pressWindowMenuItem(appElement: appElement, matchingTitle: request.windowTitle)
                }
                if let wid = request.windowID {
                    _ = SkyLightBridge.focusWindow(pid: request.pid, windowID: wid)
                }
                if let ax = axElement {
                    AXUIElementSetMessagingTimeout(ax, 0.4)
                    AccessibilityBridge.setBoolAttribute(ax, kAXMainAttribute, value: true)
                    AccessibilityBridge.performAction(ax, kAXRaiseAction)
                    AccessibilityBridge.setBoolAttribute(ax, kAXFocusedAttribute, value: true)
                }
                return
            }
        }

        // Current Space verification: re-assert raise/main if the target window is not yet focused.
        let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        if frontPID != request.pid {
            if let wid = request.windowID {
                _ = SkyLightBridge.focusWindow(pid: request.pid, windowID: wid)
            }
        }

        if let ax = axElement {
            AXUIElementSetMessagingTimeout(ax, 0.4)
            let focusedWin = AccessibilityBridge.copyElementAttribute(appElement, kAXFocusedWindowAttribute)
            if focusedWin == nil || !CFEqual(focusedWin!, ax) {
                AccessibilityBridge.setBoolAttribute(ax, kAXMainAttribute, value: true)
                AccessibilityBridge.performAction(ax, kAXRaiseAction)
            }
        }
    }

    private nonisolated static func resolveLiveAXElement(pid: pid_t, windowID: CGWindowID) -> AXUIElement? {
        let appElement = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(appElement, 0.3)

        var published = AccessibilityBridge.copyElementsAttribute(appElement, kAXWindowsAttribute)
        if let focused = AccessibilityBridge.copyElementAttribute(appElement, kAXFocusedWindowAttribute) {
            published.append(focused)
        }
        if let main = AccessibilityBridge.copyElementAttribute(appElement, kAXMainWindowAttribute) {
            published.append(main)
        }

        for element in published {
            if AccessibilityBridge.windowID(for: element) == windowID {
                return element
            }
        }

        if SkyLightBridge.hasRemoteAXSupport {
            return SkyLightBridge.resolveRemoteAXWindows(
                pid: pid,
                wantedWindowIDs: [windowID],
                budgetMs: 250
            )[windowID]
        }

        return nil
    }

    private nonisolated static func pressWindowMenuItem(appElement: AXUIElement, matchingTitle targetTitle: String) -> Bool {
        guard let menuBar = AccessibilityBridge.copyElementAttribute(appElement, kAXMenuBarAttribute) else {
            return false
        }
        let barItems = AccessibilityBridge.copyElementsAttribute(menuBar, kAXChildrenAttribute)
        guard let windowBarItem = barItems.first(where: { item in
            let title = AccessibilityBridge.copyStringAttribute(item, kAXTitleAttribute) ?? ""
            return title.localizedCaseInsensitiveCompare("Window") == .orderedSame
        }) else {
            return false
        }

        let subMenus = AccessibilityBridge.copyElementsAttribute(windowBarItem, kAXChildrenAttribute)
        guard let windowMenu = subMenus.first else {
            return false
        }

        let menuItems = AccessibilityBridge.copyElementsAttribute(windowMenu, kAXChildrenAttribute)
        let matches = menuItems.filter { item in
            let role = AccessibilityBridge.copyStringAttribute(item, kAXRoleAttribute)
            guard role == kAXMenuItemRole else { return false }
            let title = (AccessibilityBridge.copyStringAttribute(item, kAXTitleAttribute) ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return title == targetTitle
        }

        guard matches.count == 1 else {
            return false
        }
        return AccessibilityBridge.performAction(matches[0], kAXPressAction)
    }
}
