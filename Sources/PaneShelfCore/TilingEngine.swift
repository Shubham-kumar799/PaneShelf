import Foundation

public enum TilePosition: String, CaseIterable, Codable, Sendable, Identifiable {
    case leftHalf
    case rightHalf
    case topHalf
    case bottomHalf
    case topLeft
    case topRight
    case bottomLeft
    case bottomRight
    case leftTwoThirds
    case rightThird
    case maximize
    case center

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .leftHalf: return "Left Half"
        case .rightHalf: return "Right Half"
        case .topHalf: return "Top Half"
        case .bottomHalf: return "Bottom Half"
        case .topLeft: return "Top Left"
        case .topRight: return "Top Right"
        case .bottomLeft: return "Bottom Left"
        case .bottomRight: return "Bottom Right"
        case .leftTwoThirds: return "Left 2/3"
        case .rightThird: return "Right 1/3"
        case .maximize: return "Maximize"
        case .center: return "Center"
        }
    }

    public var symbolName: String {
        switch self {
        case .leftHalf: return "rectangle.lefthalf.filled"
        case .rightHalf: return "rectangle.righthalf.filled"
        case .topHalf: return "rectangle.tophalf.filled"
        case .bottomHalf: return "rectangle.bottomhalf.filled"
        case .topLeft: return "rectangle.inset.topleft.filled"
        case .topRight: return "rectangle.inset.topright.filled"
        case .bottomLeft: return "rectangle.inset.bottomleft.filled"
        case .bottomRight: return "rectangle.inset.bottomright.filled"
        case .leftTwoThirds: return "rectangle.split.2x1.fill"
        case .rightThird: return "rectangle.rightthird.inset.filled"
        case .maximize: return "rectangle.inset.filled"
        case .center: return "rectangle.center.inset.filled"
        }
    }
}

public enum GroupTileLayout: String, CaseIterable, Codable, Sendable, Identifiable {
    case verticalStackLeft
    case verticalStackCenter
    case verticalStackRight
    case sideBySideColumns
    case autoGrid

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .verticalStackLeft: return "Stack Left"
        case .verticalStackCenter: return "Stack Center"
        case .verticalStackRight: return "Stack Right"
        case .sideBySideColumns: return "Side-by-Side Columns"
        case .autoGrid: return "Auto Grid"
        }
    }

    public var symbolName: String {
        switch self {
        case .verticalStackLeft: return "rectangle.split.1x2.fill"
        case .verticalStackCenter: return "rectangle.split.1x2"
        case .verticalStackRight: return "rectangle.split.1x2.fill"
        case .sideBySideColumns: return "rectangle.split.3x1"
        case .autoGrid: return "square.grid.2x2"
        }
    }
}

public struct TilingEngine: Sendable {
    public init() {}

    public static func frame(
        for position: TilePosition,
        in usableFrame: ScreenRect,
        gap: Double = 6
    ) -> ScreenRect {
        let g = max(0, gap)
        let left = (usableFrame.minX + g).rounded()
        let top = (usableFrame.minY + g).rounded()
        let innerW = max(100, (usableFrame.width - g * 2.0).rounded())
        let innerH = max(100, (usableFrame.height - g * 2.0).rounded())

        let halfW = floor((innerW - g) / 2.0)
        let rightHalfW = max(50, innerW - g - halfW)
        let halfH = floor((innerH - g) / 2.0)
        let bottomHalfH = max(50, innerH - g - halfH)

        let twoThirdW = floor((innerW - g) * 2.0 / 3.0)
        let oneThirdW = max(50, innerW - g - twoThirdW)

        let result: ScreenRect
        switch position {
        case .leftHalf:
            result = ScreenRect(x: left, y: top, width: halfW, height: innerH)
        case .rightHalf:
            result = ScreenRect(x: left + halfW + g, y: top, width: rightHalfW, height: innerH)
        case .topHalf:
            result = ScreenRect(x: left, y: top, width: innerW, height: halfH)
        case .bottomHalf:
            result = ScreenRect(x: left, y: top + halfH + g, width: innerW, height: bottomHalfH)
        case .topLeft:
            result = ScreenRect(x: left, y: top, width: halfW, height: halfH)
        case .topRight:
            result = ScreenRect(x: left + halfW + g, y: top, width: rightHalfW, height: halfH)
        case .bottomLeft:
            result = ScreenRect(x: left, y: top + halfH + g, width: halfW, height: bottomHalfH)
        case .bottomRight:
            result = ScreenRect(x: left + halfW + g, y: top + halfH + g, width: rightHalfW, height: bottomHalfH)
        case .leftTwoThirds:
            result = ScreenRect(x: left, y: top, width: twoThirdW, height: innerH)
        case .rightThird:
            result = ScreenRect(x: left + twoThirdW + g, y: top, width: oneThirdW, height: innerH)
        case .maximize:
            result = ScreenRect(x: left, y: top, width: innerW, height: innerH)
        case .center:
            let w = (innerW * 0.72).rounded()
            let h = (innerH * 0.76).rounded()
            let x = (left + (innerW - w) / 2.0).rounded()
            let y = (top + (innerH - h) / 2.0).rounded()
            result = ScreenRect(x: x, y: y, width: w, height: h)
        }

        return result.rounded()
    }

    public static func groupFrames(
        count: Int,
        layout: GroupTileLayout,
        in usableFrame: ScreenRect,
        gap: Double = 6
    ) -> [ScreenRect] {
        guard count > 0 else { return [] }

        let g = max(0, gap)
        let left = (usableFrame.minX + g).rounded()
        let top = (usableFrame.minY + g).rounded()
        let innerW = max(100, (usableFrame.width - g * 2.0).rounded())
        let innerH = max(100, (usableFrame.height - g * 2.0).rounded())

        switch layout {
        case .verticalStackLeft, .verticalStackCenter, .verticalStackRight:
            let preferredW = (innerW * 0.60).rounded()
            let colW = min(innerW, max(min(innerW, 420.0), preferredW))
            let colX: Double
            switch layout {
            case .verticalStackLeft:
                colX = left
            case .verticalStackCenter:
                colX = (left + (innerW - colW) / 2.0).rounded()
            case .verticalStackRight:
                colX = left + innerW - colW
            default:
                colX = left
            }

            let totalGapY = g * Double(count - 1)
            let availableH = max(Double(count), innerH - totalGapY)
            let baseH = floor(availableH / Double(count))
            var frames: [ScreenRect] = []
            frames.reserveCapacity(count)

            for index in 0..<count {
                let y = top + Double(index) * (baseH + g)
                let height: Double
                if index == count - 1 {
                    height = max(1, (top + innerH) - y)
                } else {
                    height = max(1, baseH)
                }
                frames.append(ScreenRect(x: colX, y: y, width: colW, height: height).rounded())
            }
            return frames

        case .sideBySideColumns:
            if count == 1 {
                return [ScreenRect(x: left, y: top, width: innerW, height: innerH).rounded()]
            }
            let totalGapX = g * Double(count - 1)
            let availableW = max(Double(count), innerW - totalGapX)
            let baseW = floor(availableW / Double(count))
            var frames: [ScreenRect] = []
            frames.reserveCapacity(count)

            for index in 0..<count {
                let x = left + Double(index) * (baseW + g)
                let width: Double
                if index == count - 1 {
                    width = max(1, (left + innerW) - x)
                } else {
                    width = max(1, baseW)
                }
                frames.append(ScreenRect(x: x, y: top, width: width, height: innerH).rounded())
            }
            return frames

        case .autoGrid:
            if count == 1 {
                return [ScreenRect(x: left, y: top, width: innerW, height: innerH).rounded()]
            }
            let cols = Int(ceil(sqrt(Double(count))))
            let rows = Int(ceil(Double(count) / Double(cols)))
            let totalGapY = g * Double(rows - 1)
            let availableH = max(Double(rows), innerH - totalGapY)
            let baseRowH = floor(availableH / Double(rows))

            var frames: [ScreenRect] = []
            frames.reserveCapacity(count)

            for row in 0..<rows {
                let rowY = top + Double(row) * (baseRowH + g)
                let rowH: Double
                if row == rows - 1 {
                    rowH = max(1, (top + innerH) - rowY)
                } else {
                    rowH = max(1, baseRowH)
                }

                let startIdx = row * cols
                let endIdx = min(count, startIdx + cols)
                let colsInRow = endIdx - startIdx
                let totalGapX = g * Double(colsInRow - 1)
                let availableW = max(Double(colsInRow), innerW - totalGapX)
                let baseColW = floor(availableW / Double(colsInRow))

                for col in 0..<colsInRow {
                    let colX = left + Double(col) * (baseColW + g)
                    let colW: Double
                    if col == colsInRow - 1 {
                        colW = max(1, (left + innerW) - colX)
                    } else {
                        colW = max(1, baseColW)
                    }
                    frames.append(ScreenRect(x: colX, y: rowY, width: colW, height: rowH).rounded())
                }
            }
            return frames
        }
    }
}
