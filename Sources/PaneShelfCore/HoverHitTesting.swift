import Foundation

public struct HoverTargetRect: Equatable, Sendable {
    public let id: UUID
    public let rect: ScreenRect
    public let clippedToScrollViewport: Bool

    public init(id: UUID, rect: ScreenRect, clippedToScrollViewport: Bool) {
        self.id = id
        self.rect = rect
        self.clippedToScrollViewport = clippedToScrollViewport
    }
}

public enum HoverHitTester {
    public static func topLeftPointer(mouseInWindow: ScreenPoint, panelHeight: Double) -> ScreenPoint {
        ScreenPoint(x: mouseInWindow.x, y: panelHeight - mouseInWindow.y)
    }

    public static func intersection(_ lhs: ScreenRect, _ rhs: ScreenRect) -> ScreenRect? {
        let left = max(lhs.minX, rhs.minX)
        let top = max(lhs.minY, rhs.minY)
        let right = min(lhs.maxX, rhs.maxX)
        let bottom = min(lhs.maxY, rhs.maxY)
        guard right > left, bottom > top else {
            return nil
        }
        return ScreenRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    public static func hitTest(
        pointer: ScreenPoint,
        targets: [HoverTargetRect],
        scrollViewport: ScreenRect?
    ) -> UUID? {
        var bestID: UUID?
        var bestArea = Double.infinity

        for target in targets {
            let effectiveRect: ScreenRect
            if target.clippedToScrollViewport {
                guard let scrollViewport, let clipped = intersection(target.rect, scrollViewport) else {
                    continue
                }
                effectiveRect = clipped
            } else {
                effectiveRect = target.rect
            }

            guard !effectiveRect.isEmpty else {
                continue
            }

            // Half-open containment ensures touching adjacent rows never tie on a shared edge.
            guard pointer.x >= effectiveRect.minX,
                  pointer.x < effectiveRect.maxX,
                  pointer.y >= effectiveRect.minY,
                  pointer.y < effectiveRect.maxY else {
                continue
            }

            let area = effectiveRect.width * effectiveRect.height
            if area < bestArea {
                bestArea = area
                bestID = target.id
            } else if area == bestArea, let currentBest = bestID, target.id.uuidString < currentBest.uuidString {
                bestID = target.id
            }
        }

        return bestID
    }
}
