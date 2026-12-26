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
    @Published var activeDragCount: Int = 0
    @Published var activePopoverCount: Int = 0
    @Published var shelfSheetMode: ShelfSheetMode?
    @Published var renamingWindow: LiveWindow?
    @Published var statusMessage: String?

    let settings: AppSettings
    let shelfStore: ShelfStore
    let windowMonitor: WindowMonitor
    let thumbnailService: ThumbnailService

    var sidebarScreenProvider: (() -> NSScreen?)?
    var onOpenSettings: (() -> Void)?
    var onRequestHideSidebar: ((Bool) -> Void)?

    private var navigator = KeyboardNavigator()
    private var sessionShelfByWindowID: [CGWindowID: UUID] = [:]
    private var sessionUnassignedWindowIDs: Set<CGWindowID> = []
    private var sessionAliasByWindowID: [CGWindowID: String] = [:]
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

    func resetTransientInteractionState() {
        activeDragCount = 0
        activePopoverCount = 0
    }

    var allShelves: [ShelfDefinition] {
        shelfStore.shelves
    }

    private var scopedWindows: [LiveWindow] {
        settings.showAllSpaces
            ? windowMonitor.windows
            : windowMonitor.windows.filter(\.isOnCurrentSpace)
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
                self.pruneSessionStateIfNeeded(for: windows)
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

        settings.$showThumbnails
            .receive(on: RunLoop.main)
            .sink { [weak self] enabled in
                guard let self else { return }
                if enabled {
                    self.thumbnailService.captureIfNeeded(
                        for: self.windowMonitor.windows,
                        enabled: true,
                        force: true
                    )
                } else {
                    self.thumbnailService.clear()
                }
            }
            .store(in: &cancellables)
    }

    private func pruneSessionStateIfNeeded(for windows: [LiveWindow]) {
        guard windowMonitor.isAccessibilityGranted, !windows.isEmpty else { return }
        let liveIDs = Set(windows.compactMap(\.cgWindowID))
        sessionAliasByWindowID = sessionAliasByWindowID.filter { liveIDs.contains($0.key) }
        sessionShelfByWindowID = sessionShelfByWindowID.filter { liveIDs.contains($0.key) }
        sessionUnassignedWindowIDs = sessionUnassignedWindowIDs.intersection(liveIDs)
    }

    // MARK: - Custom Window Naming & Disambiguation

    private func windowsSharingSignature(with window: LiveWindow) -> [LiveWindow] {
        guard window.hasKnownTitle else { return [window] }
        let key = window.signature.canonicalKey
        return windowMonitor.windows.filter { $0.hasKnownTitle && $0.signature.canonicalKey == key }
    }

    private func isSignatureAmbiguous(for window: LiveWindow) -> Bool {
        windowsSharingSignature(with: window).count > 1
    }

    func customName(for window: LiveWindow) -> String? {
        if let wid = window.cgWindowID, let sessionAlias = sessionAliasByWindowID[wid] {
            return sessionAlias
        }
        guard window.hasKnownTitle else { return nil }
        let siblings = windowsSharingSignature(with: window)
        if siblings.count > 1 && siblings.contains(where: { sibling in
            sibling.cgWindowID.flatMap { sessionAliasByWindowID[$0] } != nil
        }) {
            return nil
        }
        return shelfStore.customName(for: window.signature)
    }

    func displayName(for window: LiveWindow) -> String {
        customName(for: window) ?? window.displayTitle
    }

    func displaySubtitle(for window: LiveWindow) -> String? {
        if let custom = customName(for: window) {
            if window.hasKnownTitle && window.displayTitle.caseInsensitiveCompare(custom) != .orderedSame {
                return "\(window.appName) · \(window.displayTitle)"
            }
            return window.appName
        }
        if let sub = window.subtitle {
            return sub
        }
        let targetKey = window.displayTitle.lowercased()
        let duplicateCount = windowMonitor.windows.filter {
            $0.bundleIdentifier == window.bundleIdentifier &&
                $0.displayTitle.lowercased() == targetKey
        }.count
        if duplicateCount > 1 {
            return window.spaceLabel ?? (window.isOnCurrentSpace ? "Current Space" : "Other Space")
        }
        return nil
    }

    func presentRenameWindow(_ window: LiveWindow) {
        renamingWindow = window
    }

    func saveWindowName(_ newName: String, for window: LiveWindow) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        let isUniqueSignature = window.hasKnownTitle && !isSignatureAmbiguous(for: window)

        if trimmed.isEmpty {
            if let wid = window.cgWindowID {
                sessionAliasByWindowID.removeValue(forKey: wid)
            }
            if isUniqueSignature {
                shelfStore.removeCustomName(for: window.signature)
            }
            showStatus("Reset window name")
        } else {
            if let wid = window.cgWindowID {
                sessionAliasByWindowID[wid] = trimmed
            }
            if isUniqueSignature {
                shelfStore.setCustomName(trimmed, for: window.signature)
            }
            showStatus("Renamed to \"\(trimmed)\"")
        }

        renamingWindow = nil
        rebuildSections()
    }

    func resetWindowName(for window: LiveWindow) {
        saveWindowName("", for: window)
    }

    // MARK: - Section Building

    func rebuildSections() {
        let baseWindows = scopedWindows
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
                    customName: customName(for: window),
                    appName: window.appName,
                    bundleIdentifier: window.bundleIdentifier,
                    subtitle: displaySubtitle(for: window),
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
                    customName: customName(for: window),
                    appName: window.appName,
                    bundleIdentifier: window.bundleIdentifier,
                    subtitle: displaySubtitle(for: window)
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
    }

    // MARK: - Window Actions

    func focus(_ window: LiveWindow) {
        isSearchFocused = false
        let switchesSpace = !window.isOnCurrentSpace
        WindowActions.focus(window)
        navigator.select(window.id)
        selectedWindowID = window.id
        scheduleRefresh(after: 180_000_000)
        if switchesSpace {
            scheduleRefresh(after: 650_000_000)
        }
    }

    func close(_ window: LiveWindow) {
        let label = displayName(for: window)
        WindowActions.close(window)
        showStatus("Closed \"\(label)\"")
        scheduleRefresh()
    }

    // MARK: - Collapse State

    func toggleSectionCollapsed(_ section: WindowSection) {
        switch section.kind {
        case .shelf(let shelf):
            _ = shelfStore.toggleShelfCollapsed(id: shelf.id)
        case .app(let bundleID, _, _):
            _ = shelfStore.toggleAppCollapsed(bundleIdentifier: bundleID)
        case .unassigned:
            return
        }
        rebuildSections()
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
        let siblings = windowsSharingSignature(with: window)
        let isShared = window.hasKnownTitle && siblings.count > 1

        if isShared {
            for sibling in siblings where sibling.cgWindowID != window.cgWindowID {
                if let siblingWID = sibling.cgWindowID,
                   sessionShelfByWindowID[siblingWID] == nil,
                   !sessionUnassignedWindowIDs.contains(siblingWID) {
                    if let existing = shelfStore.shelfID(for: sibling.signature) {
                        sessionShelfByWindowID[siblingWID] = existing
                    } else {
                        sessionUnassignedWindowIDs.insert(siblingWID)
                    }
                }
            }
        }

        if let wid = window.cgWindowID {
            sessionUnassignedWindowIDs.remove(wid)
            sessionShelfByWindowID[wid] = shelfID
        }
        if window.hasKnownTitle && !isShared {
            shelfStore.assign(signature: window.signature, toShelf: shelfID)
        }
        if let shelf = shelfStore.shelf(id: shelfID) {
            showStatus("Moved to \"\(shelf.name)\"")
        }
        rebuildSections()
    }

    func removeWindowFromShelf(_ window: LiveWindow) {
        let siblings = windowsSharingSignature(with: window)
        let isShared = window.hasKnownTitle && siblings.count > 1

        if isShared {
            for sibling in siblings where sibling.cgWindowID != window.cgWindowID {
                if let siblingWID = sibling.cgWindowID,
                   sessionShelfByWindowID[siblingWID] == nil,
                   !sessionUnassignedWindowIDs.contains(siblingWID),
                   let existing = shelfStore.shelfID(for: sibling.signature) {
                    sessionShelfByWindowID[siblingWID] = existing
                }
            }
        }

        if let wid = window.cgWindowID {
            sessionShelfByWindowID.removeValue(forKey: wid)
            sessionUnassignedWindowIDs.insert(wid)
        }
        if window.hasKnownTitle && !isShared {
            shelfStore.unassign(signature: window.signature)
        }
        showStatus("Removed from shelf")
        rebuildSections()
    }

    func shelfID(for window: LiveWindow) -> UUID? {
        resolvedShelfID(for: window)
    }

    private func resolvedShelfID(for window: LiveWindow) -> UUID? {
        if let wid = window.cgWindowID {
            if sessionUnassignedWindowIDs.contains(wid) {
                return nil
            }
            if let sessionShelfID = sessionShelfByWindowID[wid] {
                if shelfStore.shelf(id: sessionShelfID) != nil {
                    if window.hasKnownTitle &&
                        !isSignatureAmbiguous(for: window) &&
                        shelfStore.shelfID(for: window.signature) != sessionShelfID {
                        shelfStore.assign(signature: window.signature, toShelf: sessionShelfID)
                    }
                    return sessionShelfID
                } else {
                    sessionShelfByWindowID.removeValue(forKey: wid)
                }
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

    func refreshThumbnails(force: Bool = false) {
        thumbnailService.captureIfNeeded(
            for: windowMonitor.windows,
            enabled: settings.showThumbnails,
            force: force
        )
    }

    func refreshWindows() {
        windowMonitor.refresh()
        if settings.showThumbnails {
            refreshThumbnails(force: true)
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
