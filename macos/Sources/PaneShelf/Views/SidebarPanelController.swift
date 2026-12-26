import AppKit
import Combine
import PaneShelfCore
import QuartzCore
import SwiftUI

final class NonActivatingSidebarPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}

final class EdgeTriggerView: NSView {
    var edge: SidebarEdge = .left
    var onMouseEntered: (@MainActor () -> Void)?
    var onClicked: (@MainActor () -> Void)?
    private var trackingArea: NSTrackingArea?
    private var isHovering = false

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        // Non-zero alpha ensures WindowServer hit-tests the strip over fullscreen windows.
        NSColor(white: 0.5, alpha: 0.01).setFill()
        bounds.fill()

        let pillWidth: CGFloat = 3
        let pillHeight: CGFloat = min(56, max(16, bounds.height - 8))
        let pillX: CGFloat = (edge == .left) ? 1 : max(0, bounds.width - pillWidth - 1)
        let pillY: CGFloat = (bounds.height - pillHeight) * 0.5
        let pillRect = NSRect(x: pillX, y: pillY, width: pillWidth, height: pillHeight)
        let pillPath = NSBezierPath(roundedRect: pillRect, xRadius: 1.5, yRadius: 1.5)

        let whiteAlpha: CGFloat = isHovering ? 0.58 : 0.34
        NSColor.white.withAlphaComponent(whiteAlpha).setFill()
        pillPath.fill()
        NSColor.black.withAlphaComponent(0.25).setStroke()
        pillPath.lineWidth = 0.5
        pillPath.stroke()
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        isHovering = true
        needsDisplay = true
        onMouseEntered?()
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        onMouseEntered?()
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        isHovering = false
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        super.mouseDown(with: event)
        onClicked?()
    }
}

final class SidebarHoverContainerView: NSView {
    var onHoverChanged: (@MainActor (Bool) -> Void)?
    private var trackingArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        var options: NSTrackingArea.Options = [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect]
        if let window, window.isVisible {
            let mouseInScreen = NSEvent.mouseLocation
            if window.frame.contains(mouseInScreen) {
                let mouseInWindow = window.convertPoint(fromScreen: mouseInScreen)
                let mouseInView = convert(mouseInWindow, from: nil)
                if visibleRect.contains(mouseInView) {
                    options.insert(.assumeInside)
                }
            }
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: options,
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        onHoverChanged?(true)
        HoverCoordinator.shared.update(in: window)
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        HoverCoordinator.shared.update(in: window)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        onHoverChanged?(false)
        HoverCoordinator.shared.clearHover(in: window)
    }
}

@MainActor
final class SidebarPanelController {
    private static let sidebarWindowLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.popUpMenuWindow)) - 1)
    private static let panelCollectionBehavior: NSWindow.CollectionBehavior = [
        .canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle
    ]

    private let settings: AppSettings
    private let viewModel: WorkspaceViewModel

    private var sidebarPanel: NonActivatingSidebarPanel?
    private var edgeTriggerPanels: [NSPanel] = []
    private var currentScreen: NSScreen?
    private var isSidebarVisible = false
    private var isHoveringSidebar = false
    private var isMenuTracking = false
    private var animationGeneration: UInt64 = 0
    private var edgePollTimer: Timer?
    private var keyMonitor: Any?
    private var localInteractionMonitor: Any?
    private var outsideClickMonitor: Any?
    private var screenObserver: NSObjectProtocol?
    private var spaceObserver: NSObjectProtocol?
    private var sleepWakeObservers: [NSObjectProtocol] = []
    private var distributedObservers: [NSObjectProtocol] = []
    private var menuObservers: [NSObjectProtocol] = []
    private var wakeRecoveryTask: Task<Void, Never>?
    private var spaceSettleTask: Task<Void, Never>?
    private var suppressEdgeTriggerUntil: Date = .distantPast
    private var lastShownAt: Date = .distantPast
    private var lastCursorInsideAt: Date = .distantPast
    private var lastPanelInteractionAt: Date = .distantPast
    var onToggleHotKey: (() -> Void)?
    var isSettingsWindowOpen: (() -> Bool)?

    private var cancellables: Set<AnyCancellable> = []

    var activeScreen: NSScreen? {
        currentScreen ?? ScreenGeometryBridge.targetScreen(for: settings.displayTargeting)
    }

    var isVisible: Bool {
        isSidebarVisible
    }

    init(settings: AppSettings, viewModel: WorkspaceViewModel) {
        self.settings = settings
        self.viewModel = viewModel

        self.viewModel.sidebarScreenProvider = { [weak self] in
            self?.activeScreen
        }
        self.viewModel.onRequestHideSidebar = { [weak self] force in
            guard let self else { return }
            if force || self.settings.presentationMode == .autoHide {
                self.hideSidebar(animated: true)
            }
        }

        setupPanels()
        bindSettings()
        installMonitors()
        applyPresentationMode(initial: true)
    }

    func stop() {
        stopEdgePollTimer()
        wakeRecoveryTask?.cancel()
        wakeRecoveryTask = nil
        spaceSettleTask?.cancel()
        spaceSettleTask = nil
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        if let localInteractionMonitor {
            NSEvent.removeMonitor(localInteractionMonitor)
            self.localInteractionMonitor = nil
        }
        if let outsideClickMonitor {
            NSEvent.removeMonitor(outsideClickMonitor)
            self.outsideClickMonitor = nil
        }
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
            self.screenObserver = nil
        }
        if let spaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(spaceObserver)
            self.spaceObserver = nil
        }
        for observer in sleepWakeObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        sleepWakeObservers.removeAll()
        for observer in distributedObservers {
            DistributedNotificationCenter.default().removeObserver(observer)
        }
        distributedObservers.removeAll()
        for observer in menuObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        menuObservers.removeAll()
        for trigger in edgeTriggerPanels {
            trigger.orderOut(nil)
        }
        edgeTriggerPanels.removeAll()
        cancellables.removeAll()
    }

    // MARK: - Setup

    private func setupPanels() {
        let initialScreen = ScreenGeometryBridge.targetScreen(for: settings.displayTargeting)
        currentScreen = initialScreen
        let initialFrame = panelFrame(on: initialScreen, visible: true)

        let panel = NonActivatingSidebarPanel(
            contentRect: initialFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.becomesKeyOnlyIfNeeded = true
        panel.hidesOnDeactivate = false
        panel.canHide = false
        panel.level = Self.sidebarWindowLevel
        panel.acceptsMouseMovedEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.collectionBehavior = Self.panelCollectionBehavior
        panel.appearance = settings.appearanceMode.nsAppearance

        let container = SidebarHoverContainerView(frame: NSRect(origin: .zero, size: initialFrame.size))
        container.autoresizingMask = [.width, .height]
        container.onHoverChanged = { [weak self] hovering in
            self?.handleSidebarHover(hovering)
        }

        let rootView = SidebarRootView(viewModel: viewModel)
        let hostingView = NSHostingView(rootView: rootView)
        hostingView.frame = container.bounds
        hostingView.autoresizingMask = [.width, .height]
        container.addSubview(hostingView)
        panel.contentView = container
        self.sidebarPanel = panel

        rebuildEdgeTriggers()
    }

    private func previewSidebarForSettingsChange(reposition: Bool = false) {
        if reposition {
            repositionPanels(animated: false)
        }
        if isSidebarVisible, let panel = sidebarPanel {
            let now = Date()
            lastPanelInteractionAt = now
            lastShownAt = now
            panel.viewsNeedDisplay = true
            panel.contentView?.needsLayout = true
            panel.contentView?.needsDisplay = true
            panel.invalidateShadow()
            panel.orderFrontRegardless()
        } else {
            showSidebar(animated: true, makeKey: false)
        }
    }

    private func bindSettings() {
        settings.$sidebarEdge
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.previewSidebarForSettingsChange(reposition: true)
            }
            .store(in: &cancellables)

        settings.$sidebarWidth
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.previewSidebarForSettingsChange(reposition: true)
            }
            .store(in: &cancellables)

        settings.$displayTargeting
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.previewSidebarForSettingsChange(reposition: true)
            }
            .store(in: &cancellables)

        settings.$presentationMode
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.applyPresentationMode(initial: false)
            }
            .store(in: &cancellables)

        settings.$edgeHoverEnabled
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.applyEdgeHoverSetting()
            }
            .store(in: &cancellables)

        settings.$appearanceMode
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] mode in
                NSApp.appearance = mode.nsAppearance
                guard let self, let panel = self.sidebarPanel else { return }
                panel.appearance = mode.nsAppearance
                panel.contentView?.appearance = nil
                self.previewSidebarForSettingsChange(reposition: false)
            }
            .store(in: &cancellables)

        settings.$accentPresetID
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.previewSidebarForSettingsChange(reposition: false)
            }
            .store(in: &cancellables)

        settings.$rowDensity
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.previewSidebarForSettingsChange(reposition: false)
            }
            .store(in: &cancellables)

        settings.$groupingMode
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.previewSidebarForSettingsChange(reposition: false)
            }
            .store(in: &cancellables)

        settings.$showThumbnails
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.previewSidebarForSettingsChange(reposition: false)
            }
            .store(in: &cancellables)

        settings.$showAllSpaces
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.previewSidebarForSettingsChange(reposition: false)
            }
            .store(in: &cancellables)

        viewModel.$shelfSheetMode
            .receive(on: RunLoop.main)
            .sink { [weak self] mode in
                if mode != nil {
                    HoverCoordinator.shared.clearHover(in: self?.sidebarPanel)
                    self?.sidebarPanel?.orderFrontRegardless()
                    self?.sidebarPanel?.makeKey()
                }
            }
            .store(in: &cancellables)

        viewModel.$renamingWindow
            .receive(on: RunLoop.main)
            .sink { [weak self] window in
                if window != nil {
                    HoverCoordinator.shared.clearHover(in: self?.sidebarPanel)
                    self?.sidebarPanel?.orderFrontRegardless()
                    self?.sidebarPanel?.makeKey()
                }
            }
            .store(in: &cancellables)
    }

    private func installMonitors() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleScreenParametersChanged()
            }
        }

        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleActiveSpaceChanged()
            }
        }

        let wsCenter = NSWorkspace.shared.notificationCenter
        let willSleepObserver = wsCenter.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleSystemWillSleep()
            }
        }
        let wakeNames: [NSNotification.Name] = [
            NSWorkspace.didWakeNotification,
            NSWorkspace.screensDidWakeNotification,
            NSWorkspace.sessionDidBecomeActiveNotification
        ]
        let wakeObs = wakeNames.map { name in
            wsCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.handleSystemWake()
                }
            }
        }
        sleepWakeObservers = [willSleepObserver] + wakeObs

        let screenUnlockedObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("com.apple.screenIsUnlocked"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleSystemWake()
            }
        }
        distributedObservers = [screenUnlockedObserver]

        let beginMenuObserver = NotificationCenter.default.addObserver(
            forName: NSMenu.didBeginTrackingNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.isMenuTracking = true
                self?.lastPanelInteractionAt = Date()
            }
        }
        let endMenuObserver = NotificationCenter.default.addObserver(
            forName: NSMenu.didEndTrackingNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.isMenuTracking = false
                self?.lastPanelInteractionAt = Date()
                HoverCoordinator.shared.update(in: self?.sidebarPanel)
            }
        }
        menuObservers = [beginMenuObserver, endMenuObserver]

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            MainActor.assumeIsolated {
                guard let self, let panel = self.sidebarPanel else {
                    return event
                }
                let targetWindow = event.window ?? NSApp.keyWindow
                let isPanel = (targetWindow === panel && panel.isKeyWindow)
                let isAttachedSheet = (targetWindow?.sheetParent === panel && targetWindow?.isKeyWindow == true)
                guard isPanel || isAttachedSheet else {
                    return event
                }
                self.lastPanelInteractionAt = Date()
                if let activeWindow = targetWindow, self.handleTextEditShortcut(event, in: activeWindow) {
                    return nil
                }
                guard isPanel && panel.attachedSheet == nil else {
                    return event
                }
                return self.handleKeyDown(event) ? nil : event
            }
        }

        localInteractionMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel, .keyDown, .leftMouseDragged]
        ) { [weak self] event in
            MainActor.assumeIsolated {
                guard let self, let panel = self.sidebarPanel, self.isSidebarVisible else {
                    return event
                }
                let isPanelEvent = event.window === panel || event.window?.sheetParent === panel
                if isPanelEvent || (event.type == .keyDown && (panel.isKeyWindow || panel.attachedSheet?.isKeyWindow == true)) {
                    self.lastPanelInteractionAt = Date()
                }
                if event.type == .scrollWheel && event.window === panel {
                    DispatchQueue.main.async {
                        HoverCoordinator.shared.update(in: panel)
                    }
                }
                return event
            }
        }

        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleOutsideClick()
            }
        }
    }

    // MARK: - Presentation Control

    func applyPresentationMode(initial: Bool) {
        switch settings.presentationMode {
        case .lockedVisible:
            stopEdgePollTimer()
            hideEdgeTriggers()
            showSidebar(animated: !initial, makeKey: false)
        case .autoHide:
            rebuildEdgeTriggers()
            startEdgePollTimerIfNeeded()
            if initial {
                hideSidebar(animated: false)
            } else {
                suppressEdgeTriggerUntil = Date().addingTimeInterval(0.35)
                let now = Date()
                lastPanelInteractionAt = now
                lastCursorInsideAt = now
            }
        }
    }

    private func applyEdgeHoverSetting() {
        guard settings.presentationMode == .autoHide else { return }
        if settings.edgeHoverEnabled {
            if !isSidebarVisible {
                rebuildEdgeTriggers()
                startEdgePollTimerIfNeeded()
            }
        } else {
            for trigger in edgeTriggerPanels {
                trigger.orderOut(nil)
            }
            edgeTriggerPanels.removeAll()
            if !isSidebarVisible {
                stopEdgePollTimer()
            }
        }
    }

    func toggleSidebar() {
        if isSidebarVisible && (sidebarPanel?.isVisible ?? false) {
            if settings.presentationMode == .autoHide {
                hideSidebar(animated: true)
            } else if let panel = sidebarPanel, panel.isKeyWindow {
                hideSidebar(animated: true)
            } else {
                sidebarPanel?.orderFrontRegardless()
                sidebarPanel?.makeKey()
            }
        } else {
            showSidebar(animated: true, makeKey: true)
        }
    }

    func showSidebar(animated: Bool = true, makeKey: Bool = false, on overrideScreen: NSScreen? = nil) {
        guard let panel = sidebarPanel else { return }
        if NSApp.isHidden {
            NSApp.unhideWithoutActivation()
        }
        animationGeneration &+= 1
        let generation = animationGeneration

        if let overrideScreen, NSScreen.screens.contains(where: { $0 === overrideScreen }) {
            currentScreen = overrideScreen
        } else if settings.displayTargeting == .cursor {
            currentScreen = screenForCurrentMouse()
        } else {
            currentScreen = ScreenGeometryBridge.targetScreen(for: .primary)
        }
        let targetFrame = panelFrame(on: currentScreen, visible: true)
        let startFrame = panelSlideStartFrame(on: currentScreen)

        panel.canHide = false
        panel.level = Self.sidebarWindowLevel
        panel.collectionBehavior = Self.panelCollectionBehavior

        if !isSidebarVisible || !panel.isVisible || !panel.isOnActiveSpace {
            if !panel.isOnActiveSpace {
                panel.orderOut(nil)
            }
            panel.setFrame(animated ? startFrame : targetFrame, display: true)
        }
        panel.contentView?.frame = NSRect(origin: .zero, size: targetFrame.size)
        HoverCoordinator.shared.clearHover(in: panel)
        panel.orderFrontRegardless()
        if !panel.isOnActiveSpace {
            panel.orderOut(nil)
            rebindPanelWindowServerState(panel)
            panel.orderFrontRegardless()
        }

        let now = Date()
        isSidebarVisible = true
        lastShownAt = now
        lastPanelInteractionAt = now
        lastCursorInsideAt = now
        isHoveringSidebar = targetFrame.insetBy(dx: -8, dy: -8).contains(NSEvent.mouseLocation)
        hideEdgeTriggers()
        startEdgePollTimerIfNeeded()
        viewModel.refreshThumbnails(force: true)

        if animated {
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.20
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().setFrame(targetFrame, display: true)
            }, completionHandler: { [weak self] in
                Task { @MainActor in
                    guard let self, self.animationGeneration == generation, self.isSidebarVisible else { return }
                    if panel.frame != targetFrame {
                        panel.setFrame(targetFrame, display: true)
                    }
                    if !panel.isOnActiveSpace {
                        panel.orderOut(nil)
                        panel.level = Self.sidebarWindowLevel
                        panel.collectionBehavior = Self.panelCollectionBehavior
                        panel.setFrame(targetFrame, display: true)
                    }
                    panel.orderFrontRegardless()
                    if makeKey {
                        panel.makeKey()
                    }
                    HoverCoordinator.shared.update(in: panel)
                }
            })
            if makeKey {
                panel.makeKey()
            }
        } else {
            panel.setFrame(targetFrame, display: true)
            if makeKey {
                panel.makeKey()
            }
            HoverCoordinator.shared.update(in: panel)
        }
    }

    func hideSidebar(animated: Bool = true) {
        guard let panel = sidebarPanel else { return }
        guard isSidebarVisible || panel.isVisible else { return }
        animationGeneration &+= 1
        let generation = animationGeneration
        let targetFrame = panelFrame(on: currentScreen, visible: false)
        isSidebarVisible = false
        isHoveringSidebar = false
        HoverCoordinator.shared.clearHover(in: panel)

        if animated {
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.18
                context.timingFunction = CAMediaTimingFunction(name: .easeIn)
                panel.animator().setFrame(targetFrame, display: true)
            }, completionHandler: { [weak self] in
                Task { @MainActor in
                    guard let self, self.animationGeneration == generation, !self.isSidebarVisible else { return }
                    panel.orderOut(nil)
                    if self.settings.edgeHoverEnabled {
                        self.rebuildEdgeTriggers()
                    } else {
                        self.stopEdgePollTimer()
                    }
                }
            })
        } else {
            panel.setFrame(targetFrame, display: false)
            panel.orderOut(nil)
            if settings.edgeHoverEnabled {
                rebuildEdgeTriggers()
            } else {
                stopEdgePollTimer()
            }
        }
    }

    func repositionPanels(animated: Bool) {
        currentScreen = ScreenGeometryBridge.targetScreen(for: settings.displayTargeting)
        let frame = panelFrame(on: currentScreen, visible: isSidebarVisible)
        if let panel = sidebarPanel, isSidebarVisible {
            panel.contentView?.frame = NSRect(origin: .zero, size: frame.size)
            if animated {
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.18
                    panel.animator().setFrame(frame, display: true)
                }
            } else {
                panel.setFrame(frame, display: true)
            }
        }
        if !isSidebarVisible {
            rebuildEdgeTriggers()
        } else {
            hideEdgeTriggers()
        }
    }

    private func hideEdgeTriggers() {
        for trigger in edgeTriggerPanels {
            trigger.orderOut(nil)
        }
    }

    private func hasAdjacentScreen(on edge: SidebarEdge, of screen: NSScreen, atY y: CGFloat? = nil) -> Bool {
        let screens = NSScreen.screens
        guard screens.count > 1 else { return false }
        let frame = screen.frame
        let edgeX: CGFloat = (edge == .left) ? frame.minX : frame.maxX
        for other in screens where other !== screen {
            let otherFrame = other.frame
            let oppositeX: CGFloat = (edge == .left) ? otherFrame.maxX : otherFrame.minX
            guard abs(oppositeX - edgeX) <= 2.0 else { continue }
            if let y {
                if y >= otherFrame.minY && y <= otherFrame.maxY {
                    return true
                }
            } else {
                let overlapBottom = max(frame.minY, otherFrame.minY)
                let overlapTop = min(frame.maxY, otherFrame.maxY)
                if overlapTop > overlapBottom {
                    return true
                }
            }
        }
        return false
    }

    private func rebuildEdgeTriggers() {
        for trigger in edgeTriggerPanels {
            trigger.orderOut(nil)
        }
        edgeTriggerPanels.removeAll()

        guard settings.presentationMode == .autoHide,
              settings.edgeHoverEnabled,
              !isSidebarVisible else { return }

        let targetScreens: [NSScreen]
        switch settings.displayTargeting {
        case .cursor:
            targetScreens = NSScreen.screens
        case .primary:
            if let primary = ScreenGeometryBridge.targetScreen(for: .primary) {
                targetScreens = [primary]
            } else {
                targetScreens = []
            }
        }

        for screen in targetScreens {
            if NSScreen.screens.count > 1 && hasAdjacentScreen(on: settings.sidebarEdge, of: screen) {
                continue
            }
            let triggerRect = edgeTriggerFrame(on: screen)
            let trigger = NSPanel(
                contentRect: triggerRect,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            trigger.isOpaque = false
            trigger.backgroundColor = NSColor(white: 0.5, alpha: 0.01)
            trigger.hasShadow = false
            trigger.hidesOnDeactivate = false
            trigger.canHide = false
            trigger.level = .screenSaver
            trigger.collectionBehavior = Self.panelCollectionBehavior

            let triggerView = EdgeTriggerView(frame: NSRect(origin: .zero, size: triggerRect.size))
            triggerView.autoresizingMask = [.width, .height]
            triggerView.edge = settings.sidebarEdge
            triggerView.onMouseEntered = { [weak self] in
                guard let self else { return }
                self.handleEdgeHover(on: self.screenForCurrentMouse())
            }
            triggerView.onClicked = { [weak self] in
                guard let self else { return }
                self.showSidebar(animated: true, makeKey: false, on: self.screenForCurrentMouse())
            }
            trigger.contentView = triggerView
            trigger.orderFrontRegardless()
            edgeTriggerPanels.append(trigger)
        }
    }

    private func screenForCurrentMouse() -> NSScreen? {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return nil }
        let mouse = NSEvent.mouseLocation
        if let direct = screens.first(where: { $0.frame.contains(mouse) }) {
            return direct
        }
        let targetScreens: [NSScreen]
        switch settings.displayTargeting {
        case .cursor:
            targetScreens = screens
        case .primary:
            targetScreens = [ScreenGeometryBridge.targetScreen(for: .primary)].compactMap { $0 }
        }
        if let nearest = targetScreens.min(by: { lhs, rhs in
            let lhsEdgeX = (settings.sidebarEdge == .left) ? lhs.frame.minX : lhs.frame.maxX
            let rhsEdgeX = (settings.sidebarEdge == .left) ? rhs.frame.minX : rhs.frame.maxX
            return abs(mouse.x - lhsEdgeX) < abs(mouse.x - rhsEdgeX)
        }) {
            return nearest
        }
        return ScreenGeometryBridge.targetScreen(for: settings.displayTargeting)
    }

    // MARK: - Geometry Helpers

    private func panelFrame(on screen: NSScreen?, visible: Bool) -> NSRect {
        let full = screen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let visibleRect = screen?.visibleFrame ?? full
        let width = CGFloat(settings.sidebarWidth)
        let topY = visibleRect.maxY
        let bottomY = full.minY
        let height = max(200, topY - bottomY)
        let x: CGFloat
        switch settings.sidebarEdge {
        case .left:
            x = visible ? full.minX : full.minX - width - 8
        case .right:
            x = visible ? full.maxX - width : full.maxX + 8
        }
        return NSRect(x: x, y: bottomY, width: width, height: height)
    }

    private func panelSlideStartFrame(on screen: NSScreen?) -> NSRect {
        let full = screen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let visibleRect = screen?.visibleFrame ?? full
        let width = CGFloat(settings.sidebarWidth)
        let topY = visibleRect.maxY
        let bottomY = full.minY
        let height = max(200, topY - bottomY)
        let x: CGFloat
        switch settings.sidebarEdge {
        case .left:
            x = full.minX - width + 1
        case .right:
            x = full.maxX - 1
        }
        return NSRect(x: x, y: bottomY, width: width, height: height)
    }

    private func edgeTriggerFrame(on screen: NSScreen?) -> NSRect {
        let base = screen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let thickness: CGFloat = 6
        let topMargin: CGFloat = 28
        let height = max(100, base.height - topMargin)
        let x: CGFloat = (settings.sidebarEdge == .left) ? base.minX : base.maxX - thickness
        return NSRect(x: x, y: base.minY, width: thickness, height: height)
    }

    // MARK: - Hover, Polling & Auto-Hide

    private func startEdgePollTimerIfNeeded() {
        guard settings.presentationMode == .autoHide,
              (settings.edgeHoverEnabled || isSidebarVisible),
              edgePollTimer == nil else { return }
        let timer = Timer(timeInterval: 0.12, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.pollCursorForAutoHide()
            }
        }
        timer.tolerance = 0.03
        RunLoop.main.add(timer, forMode: .common)
        edgePollTimer = timer
    }

    private func stopEdgePollTimer() {
        edgePollTimer?.invalidate()
        edgePollTimer = nil
    }

    private func pollCursorForAutoHide() {
        guard settings.presentationMode == .autoHide else {
            stopEdgePollTimer()
            return
        }
        let mouse = NSEvent.mouseLocation

        if !isSidebarVisible {
            guard settings.edgeHoverEnabled else {
                stopEdgePollTimer()
                return
            }
            guard Date() >= suppressEdgeTriggerUntil else { return }
            let targetScreens: [NSScreen]
            switch settings.displayTargeting {
            case .cursor:
                targetScreens = NSScreen.screens
            case .primary:
                targetScreens = [ScreenGeometryBridge.targetScreen(for: .primary)].compactMap { $0 }
            }
            for screen in targetScreens {
                guard mouse.y >= screen.frame.minY - 1 && mouse.y <= screen.frame.maxY - 24 else {
                    continue
                }
                if hasAdjacentScreen(on: settings.sidebarEdge, of: screen, atY: mouse.y) {
                    continue
                }
                let atEdge: Bool
                switch settings.sidebarEdge {
                case .left:
                    atEdge = mouse.x >= screen.frame.minX - 1 && mouse.x <= screen.frame.minX + 6
                case .right:
                    atEdge = mouse.x >= screen.frame.maxX - 6 && mouse.x <= screen.frame.maxX + 1
                }
                if atEdge {
                    handleEdgeHover(on: screen)
                    return
                }
            }
        } else if let panel = sidebarPanel {
            let now = Date()
            if now.timeIntervalSince(lastShownAt) >= 0.45 {
                let activeFrame = (currentScreen ?? ScreenGeometryBridge.targetScreen(for: settings.displayTargeting))?.frame ?? panel.frame
                let cursorNearPanel = panel.frame.insetBy(dx: -12, dy: -12).contains(mouse)
                if !panel.isOnActiveSpace && cursorNearPanel {
                    panel.level = Self.sidebarWindowLevel
                    panel.collectionBehavior = Self.panelCollectionBehavior
                    panel.orderFrontRegardless()
                    lastCursorInsideAt = now
                    return
                }
                if !panel.isVisible || !panel.isOnActiveSpace || panel.frame.intersection(activeFrame).width < 20 {
                    isSidebarVisible = false
                    isHoveringSidebar = false
                    isMenuTracking = false
                    panel.orderOut(nil)
                    rebuildEdgeTriggers()
                    return
                }
            }
            if !panel.frame.contains(mouse) {
                HoverCoordinator.shared.clearHover(in: panel)
            }
            let inside = panel.frame.insetBy(dx: -8, dy: -8).contains(mouse)
            isHoveringSidebar = inside
            if inside {
                lastCursorInsideAt = now
                return
            }

            let hasChildWindows = !(panel.childWindows?.isEmpty ?? true)
            let hasAttachedSheet = panel.attachedSheet != nil
            let isBlocked = isMenuTracking ||
                NSEvent.pressedMouseButtons != 0 ||
                viewModel.isDragging ||
                viewModel.isPopoverOpen ||
                hasChildWindows ||
                hasAttachedSheet ||
                viewModel.shelfSheetMode != nil ||
                viewModel.renamingWindow != nil ||
                (isSettingsWindowOpen?() ?? false)

            if isBlocked {
                lastPanelInteractionAt = now
                return
            }

            let lastActivity = max(lastShownAt, max(lastCursorInsideAt, lastPanelInteractionAt))
            if now.timeIntervalSince(lastActivity) >= settings.autoHideDelay {
                hideSidebar(animated: true)
            }
        }
    }

    private func handleActiveSpaceChanged() {
        isMenuTracking = false
        suppressEdgeTriggerUntil = Date().addingTimeInterval(0.30)
        let mouse = NSEvent.mouseLocation
        let cursorOnPanel = sidebarPanel?.frame.insetBy(dx: -12, dy: -12).contains(mouse) ?? false
        let recentPanelClick = Date().timeIntervalSince(lastPanelInteractionAt) < 1.5

        if isSidebarVisible && (settings.presentationMode == .lockedVisible || cursorOnPanel || recentPanelClick) {
            if let panel = sidebarPanel {
                let now = Date()
                lastShownAt = now
                if cursorOnPanel {
                    lastCursorInsideAt = now
                }
                panel.level = Self.sidebarWindowLevel
                panel.collectionBehavior = Self.panelCollectionBehavior
                panel.orderFrontRegardless()
            }
        } else if settings.presentationMode == .autoHide && isSidebarVisible {
            hideSidebar(animated: false)
        } else {
            repositionPanels(animated: false)
            if isSidebarVisible {
                sidebarPanel?.orderFrontRegardless()
            } else if settings.edgeHoverEnabled {
                for trigger in edgeTriggerPanels {
                    trigger.orderFrontRegardless()
                }
            }
        }
        spaceSettleTask?.cancel()
        spaceSettleTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled, let self else { return }
            if self.isSidebarVisible, let panel = self.sidebarPanel {
                panel.level = Self.sidebarWindowLevel
                panel.collectionBehavior = Self.panelCollectionBehavior
                panel.orderFrontRegardless()
            } else if !self.isSidebarVisible && self.settings.presentationMode == .autoHide && self.settings.edgeHoverEnabled {
                if self.edgeTriggerPanels.isEmpty {
                    self.rebuildEdgeTriggers()
                } else {
                    for trigger in self.edgeTriggerPanels {
                        trigger.orderFrontRegardless()
                    }
                }
            }
        }
    }

    private func handleScreenParametersChanged() {
        isMenuTracking = false
        suppressEdgeTriggerUntil = Date().addingTimeInterval(0.35)
        if settings.presentationMode == .autoHide && isSidebarVisible {
            hideSidebar(animated: false)
        } else {
            repositionPanels(animated: false)
        }
        if settings.presentationMode == .autoHide {
            stopEdgePollTimer()
            if settings.edgeHoverEnabled || isSidebarVisible {
                startEdgePollTimerIfNeeded()
            }
        }
    }

    private func handleSystemWillSleep() {
        wakeRecoveryTask?.cancel()
        wakeRecoveryTask = nil
        spaceSettleTask?.cancel()
        spaceSettleTask = nil
        isMenuTracking = false
        isHoveringSidebar = false
        suppressEdgeTriggerUntil = .distantPast
        viewModel.resetTransientInteractionState()
        HoverCoordinator.shared.clearHover(in: sidebarPanel)
        if settings.presentationMode == .autoHide {
            hideSidebar(animated: false)
        }
    }

    private func rebindPanelWindowServerState(_ panel: NSPanel) {
        panel.canHide = false
        panel.level = .normal
        panel.collectionBehavior = []
        panel.collectionBehavior = Self.panelCollectionBehavior
        panel.level = Self.sidebarWindowLevel
        panel.acceptsMouseMovedEvents = true
    }

    private func handleSystemWake() {
        wakeRecoveryTask?.cancel()
        performWakeRecovery(initialPass: true)
        wakeRecoveryTask = Task { @MainActor [weak self] in
            for delayNs in [UInt64(500_000_000), UInt64(1_000_000_000), UInt64(1_500_000_000)] {
                try? await Task.sleep(nanoseconds: delayNs)
                guard !Task.isCancelled else { return }
                self?.performWakeRecovery(initialPass: false)
            }
        }
    }

    private func performWakeRecovery(initialPass: Bool) {
        isMenuTracking = false
        suppressEdgeTriggerUntil = .distantPast
        viewModel.resetTransientInteractionState()
        HoverCoordinator.shared.clearHover(in: sidebarPanel)
        currentScreen = ScreenGeometryBridge.targetScreen(for: settings.displayTargeting)

        if let panel = sidebarPanel {
            rebindPanelWindowServerState(panel)
        }

        switch settings.presentationMode {
        case .autoHide:
            if initialPass {
                animationGeneration &+= 1
                isSidebarVisible = false
                isHoveringSidebar = false
                sidebarPanel?.orderOut(nil)
            }
            if !isSidebarVisible {
                if settings.edgeHoverEnabled {
                    rebuildEdgeTriggers()
                    stopEdgePollTimer()
                    startEdgePollTimerIfNeeded()
                } else {
                    for trigger in edgeTriggerPanels {
                        trigger.orderOut(nil)
                    }
                    edgeTriggerPanels.removeAll()
                    stopEdgePollTimer()
                }
            } else {
                sidebarPanel?.orderFrontRegardless()
            }
        case .lockedVisible:
            if let panel = sidebarPanel {
                panel.orderOut(nil)
                panel.setFrame(panelFrame(on: currentScreen, visible: true), display: true)
                panel.orderFrontRegardless()
            }
        }
    }

    private func handleOutsideClick() {
        let mouse = NSEvent.mouseLocation
        if let panel = sidebarPanel, !panel.frame.contains(mouse) {
            HoverCoordinator.shared.clearHover(in: panel)
        }
        guard isSidebarVisible,
              settings.presentationMode == .autoHide,
              let panel = sidebarPanel,
              Date().timeIntervalSince(lastShownAt) >= 0.15,
              !isMenuTracking,
              !viewModel.isDragging,
              !viewModel.isPopoverOpen,
              panel.childWindows?.isEmpty ?? true,
              panel.attachedSheet == nil,
              viewModel.shelfSheetMode == nil,
              viewModel.renamingWindow == nil else {
            return
        }
        if isSettingsWindowOpen?() == true {
            lastPanelInteractionAt = Date()
            return
        }
        let clickedOwnWindow = NSApp.windows.contains { win in
            win.isVisible && win !== panel && !edgeTriggerPanels.contains(where: { $0 === win }) && win.frame.contains(mouse)
        }
        if clickedOwnWindow {
            lastPanelInteractionAt = Date()
            return
        }
        if !panel.frame.contains(mouse) {
            hideSidebar(animated: true)
        }
    }

    private func handleEdgeHover(on screen: NSScreen?) {
        guard settings.presentationMode == .autoHide,
              settings.edgeHoverEnabled,
              !isSidebarVisible,
              Date() >= suppressEdgeTriggerUntil else {
            return
        }
        showSidebar(animated: true, makeKey: false, on: screen)
    }

    private func handleSidebarHover(_ hovering: Bool) {
        isHoveringSidebar = hovering
        if hovering {
            lastCursorInsideAt = Date()
        }
    }

    // MARK: - Keyboard Navigation

    private func handleTextEditShortcut(_ event: NSEvent, in window: NSWindow) -> Bool {
        guard let text = window.firstResponder as? NSText else { return false }
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let key = event.charactersIgnoringModifiers?.lowercased()

        if modifiers == .command {
            switch key {
            case "a":
                text.selectAll(nil)
                return true
            case "c":
                text.copy(nil)
                return true
            case "x":
                text.cut(nil)
                return true
            case "v":
                text.paste(nil)
                return true
            case "z":
                if let undo = (text as? NSTextView)?.undoManager ?? window.undoManager, undo.canUndo {
                    undo.undo()
                }
                return true
            default:
                return false
            }
        }

        if modifiers == [.command, .shift], key == "z" {
            if let undo = (text as? NSTextView)?.undoManager ?? window.undoManager, undo.canRedo {
                undo.redo()
            }
            return true
        }

        return false
    }

    private func handleKeyDown(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])

        // Command+F focuses sidebar search and selects existing text
        if modifiers == .command, event.charactersIgnoringModifiers?.lowercased() == "f" {
            viewModel.isSearchFocused = true
            if let text = sidebarPanel?.firstResponder as? NSText {
                text.selectAll(nil)
            }
            return true
        }

        // Configured toggle shortcut toggles the sidebar when it already holds key focus
        if let shortcut = settings.toggleSidebarShortcut,
           modifiers == shortcut.modifiers.nsEventModifierFlags,
           event.keyCode == shortcut.keyCode {
            if !event.isARepeat {
                onToggleHotKey?()
            }
            return true
        }

        switch event.keyCode {
        case 125: // Down arrow
            viewModel.moveSelectionDown()
            return true
        case 126: // Up arrow
            viewModel.moveSelectionUp()
            return true
        case 36, 76: // Return / Enter
            if viewModel.selectedWindowID != nil {
                return viewModel.focusSelectedWindow()
            }
            return false
        case 53: // Escape
            viewModel.handleEscape()
            return true
        default:
            return false
        }
    }
}
