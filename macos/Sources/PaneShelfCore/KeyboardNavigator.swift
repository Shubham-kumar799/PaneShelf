import Foundation

public struct KeyboardNavigator: Equatable, Sendable {
    public var selectedID: String?

    public init(selectedID: String? = nil) {
        self.selectedID = selectedID
    }

    public mutating func sync(visibleIDs: [String]) {
        guard !visibleIDs.isEmpty else {
            selectedID = nil
            return
        }
        if let current = selectedID, visibleIDs.contains(current) {
            return
        }
        selectedID = nil
    }

    @discardableResult
    public mutating func moveDown(in visibleIDs: [String]) -> String? {
        guard !visibleIDs.isEmpty else {
            selectedID = nil
            return nil
        }
        guard let current = selectedID, let idx = visibleIDs.firstIndex(of: current) else {
            selectedID = visibleIDs.first
            return selectedID
        }
        let nextIdx = (idx + 1) % visibleIDs.count
        selectedID = visibleIDs[nextIdx]
        return selectedID
    }

    @discardableResult
    public mutating func moveUp(in visibleIDs: [String]) -> String? {
        guard !visibleIDs.isEmpty else {
            selectedID = nil
            return nil
        }
        guard let current = selectedID, let idx = visibleIDs.firstIndex(of: current) else {
            selectedID = visibleIDs.last
            return selectedID
        }
        let prevIdx = (idx - 1 + visibleIDs.count) % visibleIDs.count
        selectedID = visibleIDs[prevIdx]
        return selectedID
    }

    public mutating func select(_ id: String?) {
        selectedID = id
    }

    public mutating func reset() {
        selectedID = nil
    }
}
