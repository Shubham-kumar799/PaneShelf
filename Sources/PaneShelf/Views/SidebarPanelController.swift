import AppKit
import Combine
import PaneShelfCore
import QuartzCore
import SwiftUI

final class NonActivatingSidebarPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class EdgeTriggerView: NSView {
    var onMouseEntered: (@MainActor () -> Void)?
    private var trackingArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        onMouseEntered?()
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
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        onHoverChanged?(true)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        onHoverChanged?(false)
    }
}

@MainActor
final class SidebarPanelController {
    private let settings: AppSettings
    private let viewModel: WorkspaceViewModel

    private var sidebarPanel: NonActivatingSidebarPanel?
    private var edgeTriggerPanels: [NSPanel] = []
    private var currentScreen: NSScreen?
    private var isSidebarVisible = false
    private var isHoveringSidebar = false
    private var autoHideTimer: Timer?
    private var keyMonitor: Any?
    private var screenObserver: NSObjectProtocol?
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
        self.viewModel.onRequestHideSidebar = { [weak self] in
            guard let self else { return }
            if self.settings.presentationMode == .autoHide {
                self.hideSidebar(animated: true)
            }
        }

        setupPanels()
        bindSettings()
        installMonitors()
        applyPresentationMode(initial: true)
    }

    func stop() {
        autoHideTimer?.invalidate()
        autoHideTimer = nil
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
            self.screenObserver = nil
        }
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
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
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

    private func bindSettings() {
        settings.$sidebarEdge
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.repositionPanels(animated: false)
            }
            .store(in: &cancellables)

        settings.$sidebarWidth
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.repositionPanels(animated: false)
            }
            .store(in: &cancellables)

        settings.$displayTargeting
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.repositionPanels(animated: false)
            }
            .store(in: &cancellables)

        settings.$presentationMode
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.applyPresentationMode(initial: false)
            }
            .store(in: &cancellables)

        settings.$appearanceMode
            .receive(on: RunLoop.main)
            .sink { [weak self] mode in
                self?.sidebarPanel?.appearance = mode.nsAppearance
            }
            .store(in: &cancellables)

        viewModel.$shelfSheetMode
            .receive(on: RunLoop.main)
            .sink { [weak self] mode in
                if mode != nil {
                    self?.sidebarPanel?.makeKeyAndOrderFront(nil)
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
                self?.repositionPanels(animated: false)
            }
        }

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            MainActor.assumeIsolated {
                guard let self, let panel = self.sidebarPanel, panel.isKeyWindow else {
                    return event
                }
                return self.handleKeyDown(event) ? nil : event
            }
        }
    }

    // MARK: - Presentation Control

    func applyPresentationMode(initial: Bool) {
        autoHideTimer?.invalidate()
        autoHideTimer = nil
        switch settings.presentationMode {
        case .lockedVisible:
            hideEdgeTriggers()
            showSidebar(animated: !initial, makeKey: false)
        case .autoHide:
            rebuildEdgeTriggers()
            if initial {
                hideSidebar(animated: false)
            } else {
                scheduleAutoHideIfNeeded()
            }
        }
    }

    func toggleSidebar() {
        if isSidebarVisible {
            if settings.presentationMode == .autoHide {
                hideSidebar(animated: true)
            } else if let panel = sidebarPanel, panel.isKeyWindow {
                hideSidebar(animated: true)
            } else {
                sidebarPanel?.makeKeyAndOrderFront(nil)
            }
        } else {
            showSidebar(animated: true, makeKey: true)
        }
    }

    func showSidebar(animated: Bool = true, makeKey: Bool = false, on overrideScreen: NSScreen? = nil) {
        guard let panel = sidebarPanel else { return }
        if let overrideScreen {
            currentScreen = overrideScreen
        } else if settings.displayTargeting == .cursor {
            currentScreen = ScreenGeometryBridge.targetScreen(for: .cursor)
        } else {
            currentScreen = ScreenGeometryBridge.targetScreen(for: .primary)
        }
        let targetFrame = panelFrame(on: currentScreen, visible: true)
        let startFrame = panelFrame(on: currentScreen, visible: false)

        if !isSidebarVisible {
            panel.setFrame(animated ? startFrame : targetFrame, display: true)
        }
        panel.orderFrontRegardless()
        if makeKey {
            panel.makeKey()
        }
        isSidebarVisible = true
        autoHideTimer?.invalidate()

        if animated {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.20
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().setFrame(targetFrame, display: true)
            }
        } else {
            panel.setFrame(targetFrame, display: true)
        }

        if settings.presentationMode == .autoHide {
            rebuildEdgeTriggers()
        }
    }

    func hideSidebar(animated: Bool = true) {
        guard let panel = sidebarPanel, isSidebarVisible else { return }
        autoHideTimer?.invalidate()
        autoHideTimer = nil
        let targetFrame = panelFrame(on: currentScreen, visible: false)
        isSidebarVisible = false

        if animated {
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.18
                context.timingFunction = CAMediaTimingFunction(name: .easeIn)
                panel.animator().setFrame(targetFrame, display: true)
            }, completionHandler: { [weak self] in
                Task { @MainActor in
                    guard let self, !self.isSidebarVisible else { return }
                    panel.orderOut(nil)
                    if self.settings.presentationMode == .autoHide {
                        self.rebuildEdgeTriggers()
                    }
                }
            })
        } else {
            panel.setFrame(targetFrame, display: false)
            panel.orderOut(nil)
            if settings.presentationMode == .autoHide {
                rebuildEdgeTriggers()
            }
        }
    }

    func repositionPanels(animated: Bool) {
        currentScreen = ScreenGeometryBridge.targetScreen(for: settings.displayTargeting)
        let frame = panelFrame(on: currentScreen, visible: isSidebarVisible)
        if let panel = sidebarPanel {
            if animated {
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.18
                    panel.animator().setFrame(frame, display: true)
                }
            } else {
                panel.setFrame(frame, display: true)
            }
        }
        if settings.presentationMode == .autoHide {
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

    private func rebuildEdgeTriggers() {
        for trigger in edgeTriggerPanels {
            trigger.orderOut(nil)
        }
        edgeTriggerPanels.removeAll()

        guard settings.presentationMode == .autoHide else { return }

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
            let triggerRect = edgeTriggerFrame(on: screen)
            let trigger = NSPanel(
                contentRect: triggerRect,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            trigger.isOpaque = false
            trigger.backgroundColor = NSColor.clear
            trigger.hasShadow = false
            trigger.hidesOnDeactivate = false
            trigger.level = .screenSaver
            trigger.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]

            let triggerView = EdgeTriggerView(frame: NSRect(origin: .zero, size: triggerRect.size))
            triggerView.autoresizingMask = [.width, .height]
            triggerView.onMouseEntered = { [weak self, weak screen] in
                self?.handleEdgeHover(on: screen)
            }
            trigger.contentView = triggerView
            trigger.orderFrontRegardless()
            edgeTriggerPanels.append(trigger)
        }
    }

    // MARK: - Geometry Helpers

    private func panelFrame(on screen: NSScreen?, visible: Bool) -> NSRect {
        let base = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let width = CGFloat(settings.sidebarWidth)
        let height = base.height
        let x: CGFloat
        switch settings.sidebarEdge {
        case .left:
            x = visible ? base.minX : base.minX - width - 8
        case .right:
            x = visible ? base.maxX - width : base.maxX + 8
        }
        return NSRect(x: x, y: base.minY, width: width, height: height)
    }

    private func edgeTriggerFrame(on screen: NSScreen?) -> NSRect {
        let base = screen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let thickness: CGFloat = 4
        let x: CGFloat = (settings.sidebarEdge == .left) ? base.minX : base.maxX - thickness
        return NSRect(x: x, y: base.minY, width: thickness, height: base.height)
    }

    // MARK: - Hover & Auto-Hide

    private func handleEdgeHover(on screen: NSScreen?) {
        guard settings.presentationMode == .autoHide else { return }
        showSidebar(animated: true, makeKey: false, on: screen)
    }

    private func handleSidebarHover(_ hovering: Bool) {
        isHoveringSidebar = hovering
        if hovering {
            autoHideTimer?.invalidate()
            autoHideTimer = nil
        } else {
            scheduleAutoHideIfNeeded()
        }
    }

    private func scheduleAutoHideIfNeeded() {
        autoHideTimer?.invalidate()
        guard settings.presentationMode == .autoHide, isSidebarVisible else { return }
        let delay = max(0.3, settings.autoHideDelay)
        autoHideTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                let hasChildWindows = !(self.sidebarPanel?.childWindows?.isEmpty ?? true)
                let hasAttachedSheet = self.sidebarPanel?.attachedSheet != nil
                guard self.settings.presentationMode == .autoHide,
                      !self.isHoveringSidebar,
                      !self.viewModel.isSearchFocused,
                      !self.viewModel.isDragging,
                      !self.viewModel.isPopoverOpen,
                      !hasChildWindows,
                      !hasAttachedSheet,
                      self.viewModel.shelfSheetMode == nil else {
                    self.scheduleAutoHideIfNeeded()
                    return
                }
                self.hideSidebar(animated: true)
            }
        }
    }

    // MARK: - Keyboard Navigation

    private func handleKeyDown(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

        // Command+F focuses sidebar search
        if flags == .command, event.charactersIgnoringModifiers?.lowercased() == "f" {
            viewModel.isSearchFocused = true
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
