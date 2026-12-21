import Foundation

public enum GroupingMode: String, CaseIterable, Codable, Sendable, Identifiable {
    case byShelf
    case byApp

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .byShelf: return "Shelves"
        case .byApp: return "Apps"
        }
    }
}

public struct WindowSignature: Equatable, Hashable, Codable, Sendable {
    public var bundleIdentifier: String
    public var title: String
    public var documentPath: String?

    public init(bundleIdentifier: String, title: String, documentPath: String? = nil) {
        self.bundleIdentifier = bundleIdentifier
        self.title = title
        let trimmedPath = documentPath?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.documentPath = (trimmedPath?.isEmpty == false) ? trimmedPath : nil
    }

    public var normalizedTitle: String {
        Self.normalizeTitle(title)
    }

    public var canonicalKey: String {
        let bundle = bundleIdentifier.lowercased()
        if let path = documentPath, !path.isEmpty {
            return "\(bundle)|doc:\(path)"
        }
        return "\(bundle)|title:\(normalizedTitle.lowercased())"
    }

    public static func normalizeTitle(_ raw: String) -> String {
        var result = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let trailingMarkers = [
            " — Edited",
            " – Edited",
            " - Edited",
            " — edited",
            " – edited",
            " - edited",
            " • Edited",
            " •"
        ]

        var didStrip = true
        while didStrip {
            didStrip = false
            for marker in trailingMarkers {
                if result.hasSuffix(marker) {
                    result = String(result.dropLast(marker.count))
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    didStrip = true
                }
            }
            if result.hasSuffix("*") && result.count > 1 {
                result = String(result.dropLast())
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                didStrip = true
            }
            if result.hasPrefix("• ") {
                result = String(result.dropFirst(2))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                didStrip = true
            } else if result.hasPrefix("● ") {
                result = String(result.dropFirst(2))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                didStrip = true
            }
        }
        return result
    }

    /// Matches windows across relaunches and dirty/unsaved title changes.
    public func matches(_ other: WindowSignature) -> Bool {
        guard bundleIdentifier.lowercased() == other.bundleIdentifier.lowercased() else {
            return false
        }
        if canonicalKey == other.canonicalKey {
            return true
        }
        if let lhsDoc = documentPath, let rhsDoc = other.documentPath, lhsDoc == rhsDoc {
            return true
        }

        let lhsTitle = normalizedTitle.lowercased()
        let rhsTitle = other.normalizedTitle.lowercased()
        guard !lhsTitle.isEmpty, !rhsTitle.isEmpty else {
            return false
        }
        if lhsTitle == rhsTitle {
            return true
        }
        if lhsTitle.count >= 4 && rhsTitle.count >= 4 {
            if lhsTitle.hasPrefix(rhsTitle) || rhsTitle.hasPrefix(lhsTitle) {
                return true
            }
        }
        return false
    }
}

public struct ShelfDefinition: Identifiable, Equatable, Codable, Sendable {
    public var id: UUID
    public var name: String
    public var colorHex: String
    public var iconName: String
    public var isCollapsed: Bool
    public var isHiddenGroup: Bool
    public var sortOrder: Int
    public var windowSignatures: [WindowSignature]

    public init(
        id: UUID = UUID(),
        name: String,
        colorHex: String = "#4F7DF3",
        iconName: String = "tray.full.fill",
        isCollapsed: Bool = false,
        isHiddenGroup: Bool = false,
        sortOrder: Int = 0,
        windowSignatures: [WindowSignature] = []
    ) {
        self.id = id
        self.name = name
        self.colorHex = colorHex
        self.iconName = iconName
        self.isCollapsed = isCollapsed
        self.isHiddenGroup = isHiddenGroup
        self.sortOrder = sortOrder
        self.windowSignatures = windowSignatures
    }
}

public struct ShelfSnapshot: Codable, Equatable, Sendable {
    public var version: Int
    public var shelves: [ShelfDefinition]
    public var collapsedAppBundleIDs: Set<String>
    public var hiddenAppBundleIDs: Set<String>
    public var pinnedWindowKeys: Set<String>
    public var windowAliases: [String: String]

    public init(
        version: Int = 1,
        shelves: [ShelfDefinition] = [],
        collapsedAppBundleIDs: Set<String> = [],
        hiddenAppBundleIDs: Set<String> = [],
        pinnedWindowKeys: Set<String> = [],
        windowAliases: [String: String] = [:]
    ) {
        self.version = version
        self.shelves = shelves
        self.collapsedAppBundleIDs = collapsedAppBundleIDs
        self.hiddenAppBundleIDs = hiddenAppBundleIDs
        self.pinnedWindowKeys = pinnedWindowKeys
        self.windowAliases = windowAliases
    }

    private enum CodingKeys: String, CodingKey {
        case version
        case shelves
        case collapsedAppBundleIDs
        case hiddenAppBundleIDs
        case pinnedWindowKeys
        case windowAliases
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.version = try container.decodeIfPresent(Int.self, forKey: .version) ?? 1
        self.shelves = try container.decodeIfPresent([ShelfDefinition].self, forKey: .shelves) ?? []
        self.collapsedAppBundleIDs = try container.decodeIfPresent(Set<String>.self, forKey: .collapsedAppBundleIDs) ?? []
        self.hiddenAppBundleIDs = try container.decodeIfPresent(Set<String>.self, forKey: .hiddenAppBundleIDs) ?? []
        self.pinnedWindowKeys = try container.decodeIfPresent(Set<String>.self, forKey: .pinnedWindowKeys) ?? []
        self.windowAliases = try container.decodeIfPresent([String: String].self, forKey: .windowAliases) ?? [:]
    }
}
