import Foundation

public struct WindowFilterItem: Equatable, Sendable {
    public var title: String
    public var appName: String
    public var bundleIdentifier: String
    public var subtitle: String?
    public var shelfName: String?

    public init(
        title: String,
        appName: String,
        bundleIdentifier: String,
        subtitle: String? = nil,
        shelfName: String? = nil
    ) {
        self.title = title
        self.appName = appName
        self.bundleIdentifier = bundleIdentifier
        self.subtitle = subtitle
        self.shelfName = shelfName
    }
}

public struct WindowFilter: Sendable {
    public init() {}

    /// Returns true if every whitespace-separated token in `query` appears (case-insensitively)
    /// across the item's title, appName, bundleIdentifier, subtitle, or shelfName.
    public static func matches(item: WindowFilterItem, query: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }

        let tokens = trimmed
            .lowercased()
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)
        guard !tokens.isEmpty else { return true }

        let haystack = [
            item.title,
            item.appName,
            item.bundleIdentifier,
            item.subtitle ?? "",
            item.shelfName ?? ""
        ]
        .joined(separator: " ")
        .lowercased()

        return tokens.allSatisfy { haystack.contains($0) }
    }
}
