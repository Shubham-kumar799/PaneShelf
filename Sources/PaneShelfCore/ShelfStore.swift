import Foundation

public final class ShelfStore {
    public let storageURL: URL
    public private(set) var shelves: [ShelfDefinition] = []
    public private(set) var collapsedAppBundleIDs: Set<String> = []
    public private(set) var hiddenAppBundleIDs: Set<String> = []
    public private(set) var pinnedWindowKeys: Set<String> = []
    public private(set) var windowAliases: [String: String] = [:]

    private let fileManager: FileManager
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(
        storageURL: URL = ShelfStore.defaultStorageURL(),
        seedDefaultsIfMissing: Bool = true,
        fileManager: FileManager = .default
    ) {
        self.storageURL = storageURL
        self.fileManager = fileManager

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        self.encoder = encoder
        self.decoder = JSONDecoder()

        load(seedDefaultsIfMissing: seedDefaultsIfMissing)
    }

    public static func defaultStorageURL() -> URL {
        let appSupport = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return appSupport
            .appendingPathComponent("PaneShelf", isDirectory: true)
            .appendingPathComponent("shelves.json")
    }

    // MARK: - Persistence

    public func load(seedDefaultsIfMissing: Bool = true) {
        guard fileManager.fileExists(atPath: storageURL.path) else {
            if seedDefaultsIfMissing {
                shelves = Self.defaultShelves()
                save()
            } else {
                shelves = []
            }
            collapsedAppBundleIDs = []
            hiddenAppBundleIDs = []
            pinnedWindowKeys = []
            windowAliases = [:]
            return
        }

        do {
            let data = try Data(contentsOf: storageURL)
            let snapshot = try decoder.decode(ShelfSnapshot.self, from: data)
            shelves = snapshot.shelves.sorted { $0.sortOrder < $1.sortOrder }
            normalizeSortOrders()
            collapsedAppBundleIDs = snapshot.collapsedAppBundleIDs
            hiddenAppBundleIDs = snapshot.hiddenAppBundleIDs
            pinnedWindowKeys = snapshot.pinnedWindowKeys
            windowAliases = snapshot.windowAliases
        } catch {
            if seedDefaultsIfMissing {
                shelves = Self.defaultShelves()
            } else {
                shelves = []
            }
            collapsedAppBundleIDs = []
            hiddenAppBundleIDs = []
            pinnedWindowKeys = []
            windowAliases = [:]
        }
    }

    @discardableResult
    public func save() -> Bool {
        normalizeSortOrders()
        let snapshot = ShelfSnapshot(
            version: 1,
            shelves: shelves,
            collapsedAppBundleIDs: collapsedAppBundleIDs,
            hiddenAppBundleIDs: hiddenAppBundleIDs,
            pinnedWindowKeys: pinnedWindowKeys,
            windowAliases: windowAliases
        )
        do {
            let directory = storageURL.deletingLastPathComponent()
            if !fileManager.fileExists(atPath: directory.path) {
                try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            }
            let data = try encoder.encode(snapshot)
            try data.write(to: storageURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    private func normalizeSortOrders() {
        for index in shelves.indices {
            shelves[index].sortOrder = index
        }
    }

    public static func defaultShelves() -> [ShelfDefinition] {
        [
            ShelfDefinition(
                name: "Work",
                colorHex: "#4F7DF3",
                iconName: "laptopcomputer",
                sortOrder: 0
            ),
            ShelfDefinition(
                name: "Reference",
                colorHex: "#20B2A6",
                iconName: "book.fill",
                sortOrder: 1
            ),
            ShelfDefinition(
                name: "Comms",
                colorHex: "#F59E0B",
                iconName: "bubble.left.and.bubble.right.fill",
                sortOrder: 2
            )
        ]
    }

    // MARK: - Shelf CRUD

    @discardableResult
    public func createShelf(
        name: String,
        colorHex: String = "#4F7DF3",
        iconName: String = "tray.full.fill"
    ) -> ShelfDefinition {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedName = trimmed.isEmpty ? "Untitled Shelf" : trimmed
        let shelf = ShelfDefinition(
            name: resolvedName,
            colorHex: colorHex,
            iconName: iconName,
            sortOrder: shelves.count
        )
        shelves.append(shelf)
        save()
        return shelf
    }

    public func renameShelf(id: UUID, to newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let idx = shelves.firstIndex(where: { $0.id == id }) else {
            return
        }
        shelves[idx].name = trimmed
        save()
    }

    public func updateShelfStyle(id: UUID, name: String? = nil, colorHex: String, iconName: String) {
        guard let idx = shelves.firstIndex(where: { $0.id == id }) else { return }
        if let name {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                shelves[idx].name = trimmed
            }
        }
        shelves[idx].colorHex = colorHex
        shelves[idx].iconName = iconName
        save()
    }

    public func deleteShelf(id: UUID) {
        let before = shelves.count
        shelves.removeAll { $0.id == id }
        if shelves.count != before {
            normalizeSortOrders()
            save()
        }
    }

    public func reorderShelf(draggedID: UUID, before targetID: UUID?) {
        guard let fromIndex = shelves.firstIndex(where: { $0.id == draggedID }) else { return }
        if let targetID, draggedID == targetID { return }

        let moved = shelves.remove(at: fromIndex)
        if let targetID, let toIndex = shelves.firstIndex(where: { $0.id == targetID }) {
            shelves.insert(moved, at: toIndex)
        } else {
            shelves.append(moved)
        }
        normalizeSortOrders()
        save()
    }

    @discardableResult
    public func toggleShelfCollapsed(id: UUID) -> Bool {
        guard let idx = shelves.firstIndex(where: { $0.id == id }) else { return false }
        shelves[idx].isCollapsed.toggle()
        save()
        return shelves[idx].isCollapsed
    }

    public func setShelfCollapsed(id: UUID, isCollapsed: Bool) {
        guard let idx = shelves.firstIndex(where: { $0.id == id }) else { return }
        shelves[idx].isCollapsed = isCollapsed
        save()
    }

    public func setShelfHidden(id: UUID, isHidden: Bool) {
        guard let idx = shelves.firstIndex(where: { $0.id == id }) else { return }
        shelves[idx].isHiddenGroup = isHidden
        save()
    }

    // MARK: - Window Assignments

    /// Assigns a window signature to the target shelf, removing any prior match from other shelves
    /// so every window belongs to at most one shelf.
    public func assign(signature: WindowSignature, toShelf targetShelfID: UUID) {
        guard shelves.contains(where: { $0.id == targetShelfID }) else { return }

        for idx in shelves.indices {
            shelves[idx].windowSignatures.removeAll { existing in
                existing.canonicalKey == signature.canonicalKey || existing.matches(signature)
            }
        }

        if let targetIdx = shelves.firstIndex(where: { $0.id == targetShelfID }) {
            shelves[targetIdx].windowSignatures.append(signature)
        }
        save()
    }

    public func unassign(signature: WindowSignature) {
        var changed = false
        for idx in shelves.indices {
            let countBefore = shelves[idx].windowSignatures.count
            shelves[idx].windowSignatures.removeAll { existing in
                existing.canonicalKey == signature.canonicalKey || existing.matches(signature)
            }
            if shelves[idx].windowSignatures.count != countBefore {
                changed = true
            }
        }
        if changed {
            save()
        }
    }

    /// Finds the shelf owning a given window signature: exact canonical match first, then fuzzy match.
    public func shelfID(for signature: WindowSignature) -> UUID? {
        for shelf in shelves {
            if shelf.windowSignatures.contains(where: { $0.canonicalKey == signature.canonicalKey }) {
                return shelf.id
            }
        }
        for shelf in shelves {
            if shelf.windowSignatures.contains(where: { $0.matches(signature) }) {
                return shelf.id
            }
        }
        return nil
    }

    public func shelf(id: UUID) -> ShelfDefinition? {
        shelves.first { $0.id == id }
    }

    // MARK: - App Collapse / Hide & Window Pinning

    public func isAppCollapsed(bundleIdentifier: String) -> Bool {
        collapsedAppBundleIDs.contains(bundleIdentifier)
    }

    @discardableResult
    public func toggleAppCollapsed(bundleIdentifier: String) -> Bool {
        let nowCollapsed: Bool
        if collapsedAppBundleIDs.contains(bundleIdentifier) {
            collapsedAppBundleIDs.remove(bundleIdentifier)
            nowCollapsed = false
        } else {
            collapsedAppBundleIDs.insert(bundleIdentifier)
            nowCollapsed = true
        }
        save()
        return nowCollapsed
    }

    public func setAppCollapsed(bundleIdentifier: String, isCollapsed: Bool) {
        if isCollapsed {
            collapsedAppBundleIDs.insert(bundleIdentifier)
        } else {
            collapsedAppBundleIDs.remove(bundleIdentifier)
        }
        save()
    }

    public func isAppHidden(bundleIdentifier: String) -> Bool {
        hiddenAppBundleIDs.contains(bundleIdentifier)
    }

    public func setAppHidden(bundleIdentifier: String, isHidden: Bool) {
        if isHidden {
            hiddenAppBundleIDs.insert(bundleIdentifier)
        } else {
            hiddenAppBundleIDs.remove(bundleIdentifier)
        }
        save()
    }

    public func isPinned(signature: WindowSignature) -> Bool {
        pinnedWindowKeys.contains(signature.canonicalKey)
    }

    @discardableResult
    public func togglePinned(signature: WindowSignature) -> Bool {
        let key = signature.canonicalKey
        let nowPinned: Bool
        if pinnedWindowKeys.contains(key) {
            pinnedWindowKeys.remove(key)
            nowPinned = false
        } else {
            pinnedWindowKeys.insert(key)
            nowPinned = true
        }
        save()
        return nowPinned
    }

    // MARK: - Window Aliases

    public func customName(for signature: WindowSignature) -> String? {
        windowAliases[signature.canonicalKey]
    }

    public func setCustomName(_ name: String?, for signature: WindowSignature) {
        let key = signature.canonicalKey
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.isEmpty {
            if windowAliases.removeValue(forKey: key) != nil {
                save()
            }
        } else {
            windowAliases[key] = trimmed
            save()
        }
    }

    public func removeCustomName(for signature: WindowSignature) {
        if windowAliases.removeValue(forKey: signature.canonicalKey) != nil {
            save()
        }
    }
}
