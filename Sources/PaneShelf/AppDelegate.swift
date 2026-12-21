import AppKit
import Combine
import PaneShelfCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let settings = AppSettings()
    private let shelfStore = ShelfStore()
    private let windowMonitor = WindowMonitor()
    private let thumbnailService = ThumbnailService()

    private var viewModel: WorkspaceViewModel!
    private var sidebarController: SidebarPanelController!
    private var settingsController: SettingsWindowController!
    private var hotKeyManager: HotKeyManager!
    private var statusItem: NSStatusItem?
    private var cancellables: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        viewModel = WorkspaceViewModel(
            settings: settings,
            shelfStore: shelfStore,
            windowMonitor: windowMonitor,
            thumbnailService: thumbnailService
        )
        settingsController = SettingsWindowController(
            settings: settings,
            windowMonitor: windowMonitor,
            thumbnailService: thumbnailService
        )
        viewModel.onOpenSettings = { [weak self] in
            self?.settingsController.show()
        }

        sidebarController = SidebarPanelController(
            settings: settings,
            viewModel: viewModel
        )

        setupStatusItem()
        setupHotKeys()
        bindSettings()

        windowMonitor.start()
        if settings.showThumbnails {
            thumbnailService.captureIfNeeded(for: windowMonitor.windows, enabled: true)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        sidebarController?.stop()
        windowMonitor.stop()
        hotKeyManager?.unregisterAll()
        shelfStore.save()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        sidebarController?.showSidebar(animated: true, makeKey: true)
        return true
    }

    // MARK: - Menu Bar Status Item

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            let symbol = NSImage(systemSymbolName: "sidebar.squares.left", accessibilityDescription: "PaneShelf")
                ?? NSImage(systemSymbolName: "sidebar.left", accessibilityDescription: "PaneShelf")
            symbol?.isTemplate = true
            button.image = symbol
            button.toolTip = "PaneShelf — Window Manager"
        }

        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let toggleTitle = sidebarController.isVisible ? "Hide Sidebar" : "Show Sidebar"
        let toggleItem = NSMenuItem(title: toggleTitle, action: #selector(toggleSidebarAction), keyEquivalent: "s")
        toggleItem.keyEquivalentModifierMask = [.option]
        toggleItem.target = self
        menu.addItem(toggleItem)

        let desktopTitle = viewModel.isDesktopHidden ? "Restore Windows" : "Show Desktop"
        let desktopItem = NSMenuItem(title: desktopTitle, action: #selector(showDesktopAction), keyEquivalent: "d")
        desktopItem.keyEquivalentModifierMask = [.control, .option]
        desktopItem.target = self
        menu.addItem(desktopItem)

        menu.addItem(.separator())

        let shelvesItem = NSMenuItem(title: "Group by Shelves", action: #selector(groupByShelvesAction), keyEquivalent: "")
        shelvesItem.state = settings.groupingMode == .byShelf ? .on : .off
        shelvesItem.target = self
        menu.addItem(shelvesItem)

        let appsItem = NSMenuItem(title: "Group by Apps", action: #selector(groupByAppsAction), keyEquivalent: "")
        appsItem.state = settings.groupingMode == .byApp ? .on : .off
        appsItem.target = self
        menu.addItem(appsItem)

        menu.addItem(.separator())

        let pinTitle = settings.presentationMode == .lockedVisible ? "Switch to Auto-Hide" : "Lock Sidebar Visible"
        let pinItem = NSMenuItem(title: pinTitle, action: #selector(togglePresentationModeAction), keyEquivalent: "")
        pinItem.target = self
        menu.addItem(pinItem)

        let allSpacesItem = NSMenuItem(title: "Show All Spaces", action: #selector(toggleShowAllSpacesAction), keyEquivalent: "")
        allSpacesItem.state = settings.showAllSpaces ? .on : .off
        allSpacesItem.target = self
        menu.addItem(allSpacesItem)

        let refreshItem = NSMenuItem(title: "Refresh Windows", action: #selector(refreshAction), keyEquivalent: "r")
        refreshItem.target = self
        menu.addItem(refreshItem)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(openSettingsAction), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let quitItem = NSMenuItem(title: "Quit PaneShelf", action: #selector(quitAction), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
    }

    // MARK: - HotKeys & Bindings

    private func setupHotKeys() {
        hotKeyManager = HotKeyManager { [weak self] action in
            Task { @MainActor in
                self?.handleHotKey(action)
            }
        }
        hotKeyManager.registerAll(enableTilingHotkeys: settings.enableTilingHotkeys)
    }

    private func bindSettings() {
        settings.$enableTilingHotkeys
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] enabled in
                self?.hotKeyManager.registerAll(enableTilingHotkeys: enabled)
            }
            .store(in: &cancellables)
    }

    private func handleHotKey(_ action: HotKeyAction) {
        switch action {
        case .toggleSidebar:
            sidebarController.toggleSidebar()
        case .showDesktop:
            viewModel.toggleShowDesktop()
        case .tileLeftHalf:
            viewModel.tileActiveWindow(position: .leftHalf)
        case .tileRightHalf:
            viewModel.tileActiveWindow(position: .rightHalf)
        case .tileTopHalf:
            viewModel.tileActiveWindow(position: .topHalf)
        case .tileBottomHalf:
            viewModel.tileActiveWindow(position: .bottomHalf)
        case .tileMaximize:
            viewModel.tileActiveWindow(position: .maximize)
        case .tileCenter:
            viewModel.tileActiveWindow(position: .center)
        }
    }

    // MARK: - Menu Actions

    @objc private func toggleSidebarAction() {
        sidebarController.toggleSidebar()
    }

    @objc private func showDesktopAction() {
        viewModel.toggleShowDesktop()
    }

    @objc private func groupByShelvesAction() {
        settings.groupingMode = .byShelf
    }

    @objc private func groupByAppsAction() {
        settings.groupingMode = .byApp
    }

    @objc private func togglePresentationModeAction() {
        settings.presentationMode = (settings.presentationMode == .lockedVisible) ? .autoHide : .lockedVisible
    }

    @objc private func toggleShowAllSpacesAction() {
        settings.showAllSpaces.toggle()
    }

    @objc private func refreshAction() {
        viewModel.refreshWindows()
    }

    @objc private func openSettingsAction() {
        settingsController.show()
    }

    @objc private func quitAction() {
        NSApp.terminate(nil)
    }
}
