import AppKit
import Combine
import PaneShelfCore
import SwiftUI

struct WindowSection: Identifiable, Equatable {
    enum Kind: Equatable {
        case shelf(ShelfDefinition)
        case unassigned
        case app(bundleIdentifier: String, appName: String, samplePID: pid_t)
    }

    let id: String
    let kind: Kind
    let title: String
    let iconName: String
    let colorHex: String
    let isCollapsed: Bool
    let isHiddenGroup: Bool
    let windows: [LiveWindow]
    let totalCount: Int

    var isCustomShelf: Bool {
        if case .shelf = kind { return true }
        return false
    }

    var shelfID: UUID? {
        if case .shelf(let shelf) = kind { return shelf.id }
        return nil
    }

    var appBundleID: String? {
        if case .app(let bundleID, _, _) = kind { return bundleID }
        return nil
    }

    var allMinimizedOrHidden: Bool {
        !windows.isEmpty && windows.allSatisfy(\.isEffectivelyHidden)
    }
}

enum ShelfSheetMode: Identifiable, Equatable {
    case create
    case edit(ShelfDefinition)

    var id: String {
        switch self {
        case .create: return "create"
        case .edit(let shelf): return "edit-\(shelf.id.uuidString)"
        }
    }
}

@MainActor
final class WorkspaceViewModel: ObservableObject {
    @Published private(set) var sections: [WindowSection] = []
    @Published private(set) var visibleWindowIDs: [String] = []
    @Published var selectedWindowID: String?
    @Published var searchQuery: String = "" {
        didSet {
            rebuildSections()
        }
    }
    @Published var isSearchFocused: Bool = false
    @Published var isDesktopHidden: Bool = false
    @Published var activeDragCount: Int = 0
    @Published var activePopoverCount: Int = 0
    @Published var shelfSheetMode: ShelfSheetMode?
    @Published var statusMessage: String?

    let settings: AppSettings
    let shelfStore: ShelfStore
    let windowMonitor: WindowMonitor
    let thumbnailService: ThumbnailService

    var sidebarScreenProvider: (() -> NSScreen?)?
    var onOpenSettings: (() -> Void)?
    var onRequestHideSidebar: ((Bool) -> Void)?

    private var navigator = KeyboardNavigator()
    private var showDesktopSavedIDs: Set<String> = []
    private var showDesktopGraceUntil: Date = .distantPast
    private var sessionShelfByWindowID: [CGWindowID: UUID] = [:]
    private var cancellables: Set<AnyCancellable> = []
    private var statusClearTask: Task<Void, Never>?

    func requestHideSidebar() {
        onRequestHideSidebar?(true)
    }

    var isDragging: Bool {
        activeDragCount > 0
    }

    var isPopoverOpen: Bool {
        activePopoverCount > 0
    }

    func setPopoverOpen(_ open: Bool) {
        activePopoverCount = max(0, activePopoverCount + (open ? 1 : -1))
    }

    var allShelves: [ShelfDefinition] {
        shelfStore.shelves
    }

    private var scopedWindows: [LiveWindow] {
        settings.showAllSpaces
            ? windowMonitor.windows
            : windowMonitor.windows.filter { $0.isOnCurrentSpace || $0.isMinimized }
    }

    var totalOpenWindowCount: Int {
        scopedWindows.count
    }

    var activeWindow: LiveWindow? {
        scopedWindows.first(where: \.isFocused) ??
            scopedWindows.first(where: { !$0.isEffectivelyHidden && $0.isOnCurrentSpace }) ??
            scopedWindows.first(where: { !$0.isEffectivelyHidden })
    }

    init(
        settings: AppSettings,
        shelfStore: ShelfStore,
        windowMonitor: WindowMonitor,
        thumbnailService: ThumbnailService
    ) {
        self.settings = settings
        self.shelfStore = shelfStore
        self.windowMonitor = windowMonitor
        self.thumbnailService = thumbnailService

        bindPublishers()
        rebuildSections()
    }

    private func bindPublishers() {
        windowMonitor.$windows
            .receive(on: RunLoop.main)
            .sink { [weak self] windows in
                guard let self else { return }
                self.rebuildSections()
                self.thumbnailService.captureIfNeeded(
                    for: windows,
                    enabled: self.settings.showThumbnails
                )
            }
            .store(in: &cancellables)

        settings.$groupingMode
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.rebuildSections()
            }
            .store(in: &cancellables)

        settings.$showAllSpaces
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.rebuildSections()
            }
            .store(in: &cancellables)

        settings.$accentPresetID
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.rebuildSections()
            }
            .store(in: &cancellables)

        settings.$showMinimizedWindows
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.rebuildSections()
            }
            .store(in: &cancellables)

        settings.$showThumbnails
            .receive(on: RunLoop.main)
            .sink { [weak self] enabled in
                guard let self else { return }
                if enabled {
                    self.thumbnailService.captureIfNeeded(
                        for: self.windowMonitor.windows,
                        enabled: true
                    )
                } else {
                    self.thumbnailService.clear()
                }
            }
            .store(in: &cancellables)
    }

    // MARK: - Section Building

    func rebuildSections() {
        let baseWindows = settings.showMinimizedWindows
            ? scopedWindows
            : scopedWindows.filter { !$0.isEffectivelyHidden }

        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        var built: [WindowSection] = []

        switch settings.groupingMode {
        case .byShelf:
            var shelfBuckets: [UUID: [LiveWindow]] = [:]
            var unassigned: [LiveWindow] = []
            let shelfNameByID = Dictionary(uniqueKeysWithValues: shelfStore.shelves.map { ($0.id, $0.name) })

            for window in baseWindows {
                let assignedID = resolvedShelfID(for: window)
                let shelfName = assignedID.flatMap { shelfNameByID[$0] }
                let item = WindowFilterItem(
                    title: window.displayTitle,
                    appName: window.appName,
                    bundleIdentifier: window.bundleIdentifier,
                    subtitle: window.subtitle,
                    shelfName: shelfName
                )
                guard WindowFilter.matches(item: item, query: query) else { continue }

                if let assignedID {
                    shelfBuckets[assignedID, default: []].append(window)
                } else {
                    unassigned.append(window)
                }
            }

            for shelf in shelfStore.shelves {
                let bucket = shelfBuckets[shelf.id] ?? []
                if !query.isEmpty && bucket.isEmpty {
                    continue
                }
                built.append(
                    WindowSection(
                        id: "shelf-\(shelf.id.uuidString)",
                        kind: .shelf(shelf),
                        title: shelf.name,
                        iconName: shelf.iconName,
                        colorHex: shelf.colorHex,
                        isCollapsed: shelf.isCollapsed,
                        isHiddenGroup: shelf.isHiddenGroup,
                        windows: bucket,
                        totalCount: bucket.count
                    )
                )
            }

            if query.isEmpty || !unassigned.isEmpty {
                built.append(
                    WindowSection(
                        id: "unassigned",
                        kind: .unassigned,
                        title: "Other Windows",
                        iconName: "square.stack.3d.up",
                        colorHex: "#64748B",
                        isCollapsed: false,
                        isHiddenGroup: false,
                        windows: unassigned,
                        totalCount: unassigned.count
                    )
                )
            }

        case .byApp:
            var appBuckets: [String: [LiveWindow]] = [:]
            for window in baseWindows {
                let item = WindowFilterItem(
                    title: window.displayTitle,
                    appName: window.appName,
                    bundleIdentifier: window.bundleIdentifier,
                    subtitle: window.subtitle
                )
                guard WindowFilter.matches(item: item, query: query) else { continue }
                appBuckets[window.bundleIdentifier, default: []].append(window)
            }

            let sortedKeys = appBuckets.keys.sorted { lhs, rhs in
                let lhsName = appBuckets[lhs]?.first?.appName ?? lhs
                let rhsName = appBuckets[rhs]?.first?.appName ?? rhs
                return lhsName.localizedCaseInsensitiveCompare(rhsName) == .orderedAscending
            }

            for bundleID in sortedKeys {
                let bucket = appBuckets[bundleID] ?? []
                guard let sample = bucket.first else { continue }
                built.append(
                    WindowSection(
                        id: "app-\(bundleID)",
                        kind: .app(
                            bundleIdentifier: bundleID,
                            appName: sample.appName,
                            samplePID: sample.pid
                        ),
                        title: sample.appName,
                        iconName: "app.fill",
                        colorHex: AccentPreset.preset(for: settings.accentPresetID).hex,
                        isCollapsed: shelfStore.isAppCollapsed(bundleIdentifier: bundleID),
                        isHiddenGroup: shelfStore.isAppHidden(bundleIdentifier: bundleID),
                        windows: bucket,
                        totalCount: bucket.count
                    )
                )
            }
        }

        sections = built

        var flatIDs: [String] = []
        for section in built where !section.isCollapsed || !query.isEmpty {
            flatIDs.append(contentsOf: section.windows.map(\.id))
        }
        visibleWindowIDs = flatIDs
        navigator.sync(visibleIDs: flatIDs)
        selectedWindowID = navigator.selectedID

        if isDesktopHidden && Date() >= showDesktopGraceUntil {
            let stillHiddenCount = windowMonitor.windows.filter {
                showDesktopSavedIDs.contains($0.id) && $0.isEffectivelyHidden
            }.count
            if stillHiddenCount == 0 {
                isDesktopHidden = false
                showDesktopSavedIDs.removeAll()
            }
        }
    }

    // MARK: - Window Actions

    func focus(_ window: LiveWindow) {
        let switchesSpace = !window.isOnCurrentSpace
        WindowActions.focus(window)
        navigator.select(window.id)
        selectedWindowID = window.id
        scheduleRefresh(after: 180_000_000)
        if switchesSpace {
            scheduleRefresh(after: 600_000_000)
        }
    }

    func toggleMinimized(_ window: LiveWindow) {
        let isSingleWindowApp = windowMonitor.windows.filter { $0.pid == window.pid }.count <= 1
        let outcome = WindowActions.toggleMinimized(window, allowAppHideFallback: isSingleWindowApp)
        showMinimizeStatus(outcome, for: window)
        scheduleRefresh(after: 180_000_000)
    }

    func minimize(_ window: LiveWindow) {
        let isSingleWindowApp = windowMonitor.windows.filter { $0.pid == window.pid }.count <= 1
        let outcome = WindowActions.setMinimized(window, minimized: true, allowAppHideFallback: isSingleWindowApp)
        showMinimizeStatus(outcome, for: window)
        scheduleRefresh(after: 180_000_000)
    }

    private func showMinimizeStatus(_ outcome: WindowMinimizeOutcome, for window: LiveWindow) {
        switch outcome {
        case .minimized:
            showStatus("Minimized \"\(window.displayTitle)\"")
        case .restored:
            showStatus("Restored \"\(window.displayTitle)\"")
        case .hidApp:
            showStatus("Hid \(window.appName)")
        case .needsCurrentSpace:
            showStatus("Switch to window's Space to minimize")
        case .failed:
            showStatus("Could not minimize \"\(window.displayTitle)\"")
        }
    }

    func restore(_ window: LiveWindow) {
        focus(window)
    }

    func close(_ window: LiveWindow) {
        WindowActions.close(window)
        showStatus("Closed \"\(window.displayTitle)\"")
        scheduleRefresh()
    }

    func tile(_ window: LiveWindow, position: TilePosition) {
        if !window.isOnCurrentSpace || window.axElement == nil {
            focus(window)
            showStatus("Switched to window's Space — tile again")
            return
        }
        WindowActions.tile(
            window,
            position: position,
            settings: settings,
            sidebarScreen: sidebarScreenProvider?()
        )
        showStatus("\(position.displayName): \(window.displayTitle)")
        scheduleRefresh()
    }

    func tileActiveWindow(position: TilePosition) {
        guard let target = activeWindow else {
            showStatus("No active window to tile")
            return
        }
        tile(target, position: position)
    }

    func tileSection(_ section: WindowSection, layout: GroupTileLayout) {
        guard !section.windows.isEmpty else { return }
        WindowActions.tileGroup(
            section.windows,
            layout: layout,
            settings: settings,
            sidebarScreen: sidebarScreenProvider?()
        )
        showStatus("Tiled \(section.title) (\(layout.displayName))")
        scheduleRefresh()
    }

    // MARK: - Visibility & Focus Mode

    func toggleSectionCollapsed(_ section: WindowSection) {
        switch section.kind {
        case .shelf(let shelf):
            let collapsed = shelfStore.toggleShelfCollapsed(id: shelf.id)
            if settings.collapseMinimizesWindows {
                if collapsed {
                    WindowActions.hideWindows(section.windows)
                    shelfStore.setShelfHidden(id: shelf.id, isHidden: true)
                } else {
                    WindowActions.restoreWindows(section.windows)
                    shelfStore.setShelfHidden(id: shelf.id, isHidden: false)
                }
            }
        case .app(let bundleID, _, _):
            let collapsed = shelfStore.toggleAppCollapsed(bundleIdentifier: bundleID)
            if settings.collapseMinimizesWindows {
                if collapsed {
                    WindowActions.hideWindows(section.windows)
                    shelfStore.setAppHidden(bundleIdentifier: bundleID, isHidden: true)
                } else {
                    WindowActions.restoreWindows(section.windows)
                    shelfStore.setAppHidden(bundleIdentifier: bundleID, isHidden: false)
                }
            }
        case .unassigned:
            return
        }
        rebuildSections()
        scheduleRefresh()
    }

    func toggleSectionHidden(_ section: WindowSection) {
        let shouldHide = !section.allMinimizedOrHidden
        if shouldHide {
            WindowActions.hideWindows(section.windows)
            showStatus("Hid \(section.title)")
        } else {
            WindowActions.restoreWindows(section.windows)
            showStatus("Restored \(section.title)")
        }

        switch section.kind {
        case .shelf(let shelf):
            shelfStore.setShelfHidden(id: shelf.id, isHidden: shouldHide)
        case .app(let bundleID, _, _):
            shelfStore.setAppHidden(bundleIdentifier: bundleID, isHidden: shouldHide)
        case .unassigned:
            break
        }
        rebuildSections()
        scheduleRefresh()
    }

    func showOnlySection(_ section: WindowSection) {
        let keepIDs = Set(section.windows.map(\.id))
        let toHide = windowMonitor.windows.filter { !keepIDs.contains($0.id) && !$0.isMinimized }
        WindowActions.hideWindows(toHide)
        WindowActions.restoreWindows(section.windows)
        if let first = section.windows.first {
            WindowActions.focus(first)
        }
        showStatus("Focus mode: \(section.title)")
        scheduleRefresh()
    }

    func toggleShowDesktop() {
        if isDesktopHidden && !showDesktopSavedIDs.isEmpty {
            let toRestore = windowMonitor.windows.filter { showDesktopSavedIDs.contains($0.id) }
            WindowActions.restoreWindows(toRestore)
            showDesktopSavedIDs.removeAll()
            showDesktopGraceUntil = .distantPast
            isDesktopHidden = false
            showStatus("Restored \(toRestore.count) windows")
        } else {
            let visible = windowMonitor.windows.filter { !$0.isEffectivelyHidden }
            guard !visible.isEmpty else {
                showStatus("No visible windows to hide")
                return
            }
            showDesktopSavedIDs = Set(visible.map(\.id))
            showDesktopGraceUntil = Date().addingTimeInterval(1.2)
            WindowActions.hideWindows(visible)
            isDesktopHidden = true
            showStatus("Show Desktop (\(visible.count) hidden)")
        }
        scheduleRefresh()
    }

    // MARK: - Shelf CRUD & Assignments

    func presentCreateShelf() {
        shelfSheetMode = .create
    }

    func presentEditShelf(_ shelf: ShelfDefinition) {
        shelfSheetMode = .edit(shelf)
    }

    func saveShelf(editing: ShelfDefinition?, name: String, colorHex: String, iconName: String) {
        if let editing {
            shelfStore.updateShelfStyle(id: editing.id, name: name, colorHex: colorHex, iconName: iconName)
            showStatus("Updated shelf \"\(name)\"")
        } else {
            let created = shelfStore.createShelf(name: name, colorHex: colorHex, iconName: iconName)
            settings.groupingMode = .byShelf
            showStatus("Created shelf \"\(created.name)\"")
        }
        shelfSheetMode = nil
        rebuildSections()
    }

    func deleteShelf(_ shelf: ShelfDefinition) {
        shelfStore.deleteShelf(id: shelf.id)
        showStatus("Deleted shelf \"\(shelf.name)\"")
        rebuildSections()
    }

    func assignWindow(_ window: LiveWindow, toShelfID shelfID: UUID) {
        if let wid = window.cgWindowID {
            sessionShelfByWindowID[wid] = shelfID
        }
        if window.hasKnownTitle {
            shelfStore.assign(signature: window.signature, toShelf: shelfID)
        }
        if let shelf = shelfStore.shelf(id: shelfID) {
            showStatus("Moved to \"\(shelf.name)\"")
        }
        rebuildSections()
    }

    func removeWindowFromShelf(_ window: LiveWindow) {
        if let wid = window.cgWindowID {
            sessionShelfByWindowID.removeValue(forKey: wid)
        }
        if window.hasKnownTitle {
            shelfStore.unassign(signature: window.signature)
        }
        showStatus("Removed from shelf")
        rebuildSections()
    }

    func shelfID(for window: LiveWindow) -> UUID? {
        resolvedShelfID(for: window)
    }

    private func resolvedShelfID(for window: LiveWindow) -> UUID? {
        if let wid = window.cgWindowID, let sessionShelfID = sessionShelfByWindowID[wid] {
            if shelfStore.shelf(id: sessionShelfID) != nil {
                if window.hasKnownTitle && shelfStore.shelfID(for: window.signature) != sessionShelfID {
                    shelfStore.assign(signature: window.signature, toShelf: sessionShelfID)
                }
                return sessionShelfID
            } else {
                sessionShelfByWindowID.removeValue(forKey: wid)
            }
        }
        guard window.hasKnownTitle else {
            return nil
        }
        return shelfStore.shelfID(for: window.signature)
    }

    // MARK: - Drag and Drop

    func beginDrag() {
        activeDragCount += 1
    }

    func endDrag() {
        activeDragCount = max(0, activeDragCount - 1)
    }

    func handleDrop(payloads: [String], onSection section: WindowSection) -> Bool {
        defer { activeDragCount = 0 }
        guard let payload = payloads.first else { return false }

        if payload.hasPrefix("window:") {
            let windowID = String(payload.dropFirst("window:".count))
            guard let window = windowMonitor.windows.first(where: { $0.id == windowID }) else {
                return false
            }
            switch section.kind {
            case .shelf(let shelf):
                assignWindow(window, toShelfID: shelf.id)
                return true
            case .unassigned:
                removeWindowFromShelf(window)
                return true
            case .app:
                return false
            }
        } else if payload.hasPrefix("shelf:") {
            let uuidString = String(payload.dropFirst("shelf:".count))
            guard let draggedID = UUID(uuidString: uuidString) else { return false }
            switch section.kind {
            case .shelf(let targetShelf):
                shelfStore.reorderShelf(draggedID: draggedID, before: targetShelf.id)
                rebuildSections()
                return true
            case .unassigned:
                shelfStore.reorderShelf(draggedID: draggedID, before: nil)
                rebuildSections()
                return true
            case .app:
                return false
            }
        }
        return false
    }

    // MARK: - Keyboard Navigation

    func moveSelectionDown() {
        selectedWindowID = navigator.moveDown(in: visibleWindowIDs)
    }

    func moveSelectionUp() {
        selectedWindowID = navigator.moveUp(in: visibleWindowIDs)
    }

    func focusSelectedWindow() -> Bool {
        guard let id = navigator.selectedID,
              let window = windowMonitor.windows.first(where: { $0.id == id }) else {
            return false
        }
        focus(window)
        return true
    }

    func handleEscape() {
        if !searchQuery.isEmpty {
            searchQuery = ""
        } else if isSearchFocused {
            isSearchFocused = false
        } else {
            navigator.reset()
            selectedWindowID = nil
            onRequestHideSidebar?(false)
        }
    }

    func refreshWindows() {
        windowMonitor.refresh()
        if settings.showThumbnails {
            thumbnailService.captureIfNeeded(for: windowMonitor.windows, enabled: true)
        }
    }

    func showStatus(_ message: String) {
        statusClearTask?.cancel()
        statusMessage = message
        statusClearTask = Task {
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            guard !Task.isCancelled else { return }
            self.statusMessage = nil
        }
    }

    private func scheduleRefresh(after nanoseconds: UInt64 = 140_000_000) {
        Task {
            try? await Task.sleep(nanoseconds: nanoseconds)
            windowMonitor.refresh()
        }
    }
}
