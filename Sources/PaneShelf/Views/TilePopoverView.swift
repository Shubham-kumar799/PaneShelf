import PaneShelfCore
import SwiftUI

struct TilePopoverView: View {
    let accentColor: Color
    let onSelectTile: (TilePosition) -> Void

    private let columns = [
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Tile Window")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)

            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(TilePosition.allCases) { position in
                    Button {
                        onSelectTile(position)
                    } label: {
                        VStack(spacing: 3) {
                            Image(systemName: position.symbolName)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(accentColor)
                            Text(shortLabel(for: position))
                                .font(.system(size: 9, weight: .medium))
                                .lineLimit(1)
                                .foregroundStyle(.primary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(Color.primary.opacity(0.05))
                        )
                    }
                    .buttonStyle(.plain)
                    .help(position.displayName)
                }
            }
        }
        .padding(10)
        .frame(width: 244)
    }

    private func shortLabel(for position: TilePosition) -> String {
        switch position {
        case .leftHalf: return "Left"
        case .rightHalf: return "Right"
        case .topHalf: return "Top"
        case .bottomHalf: return "Bottom"
        case .topLeft: return "T-Left"
        case .topRight: return "T-Right"
        case .bottomLeft: return "B-Left"
        case .bottomRight: return "B-Right"
        case .leftTwoThirds: return "2/3 L"
        case .rightThird: return "1/3 R"
        case .maximize: return "Max"
        case .center: return "Center"
        }
    }
}
