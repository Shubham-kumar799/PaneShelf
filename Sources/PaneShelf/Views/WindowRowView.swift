import AppKit
import PaneShelfCore
import SwiftUI

struct WindowRowView: View {
    let window: LiveWindow
    let appIcon: NSImage
    let thumbnail: NSImage?
    let displayName: String
    let displaySubtitle: String?
    let hasCustomName: Bool
    let isSelected: Bool
    let accentColor: Color
    let density: RowDensity
    let shelves: [ShelfDefinition]
    let currentShelfID: UUID?

    let onFocus: () -> Void
    let onRename: () -> Void
    let onResetName: () -> Void
    let onClose: () -> Void
    let onAssignShelf: (UUID) -> Void
    let onRemoveFromShelf: () -> Void
    let onCreateShelf: () -> Void

    @State private var isHovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    // Active indicator dot
                    Circle()
                        .fill(window.isFocused ? accentColor : Color.clear)
                        .frame(width: 5, height: 5)

                    Image(nsImage: appIcon)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: density.iconSize, height: density.iconSize)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(displayName)
                            .font(.system(size: 12, weight: window.isFocused ? .semibold : .regular))
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .foregroundStyle(.primary)

                        if let subtitle = displaySubtitle {
                            Text(subtitle)
                                .font(.system(size: 10))
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .foregroundStyle(.tertiary)
                        } else if !window.isOnCurrentSpace && !window.hasKnownTitle {
                            Text("Other Space · Click to switch")
                                .font(.system(size: 10))
                                .lineLimit(1)
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture {
                    onFocus()
                }

                if !window.isOnCurrentSpace && !isHovering {
                    Text(window.spaceLabel ?? "Other Space")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(Color.primary.opacity(0.07))
                        )
                }
            }
            .padding(.trailing, isHovering ? 48 : 0)
            .overlay(alignment: .trailing) {
                HStack(spacing: 3) {
                    Menu {
                        shelfMenuItems
                    } label: {
                        Image(systemName: "tray.and.arrow.down")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.primary.opacity(0.75))
                            .frame(width: 21, height: 21)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(Color.primary.opacity(0.10))
                            )
                            .contentShape(Rectangle())
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("Move to Shelf")

                    Button {
                        onRename()
                    } label: {
                        Image(systemName: "pencil")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.primary.opacity(0.75))
                            .frame(width: 21, height: 21)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(Color.primary.opacity(0.10))
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Rename Window")
                }
                .opacity(isHovering ? 1 : 0)
                .allowsHitTesting(isHovering)
            }
            .transaction { $0.animation = nil }

            if let thumbnail {
                Image(nsImage: thumbnail)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: 160, maxHeight: 96, alignment: .leading)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.10), lineWidth: 1)
                    )
                    .padding(.leading, 13)
                    .onTapGesture {
                        onFocus()
                    }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, density.verticalPadding)
        .background(rowBackground)
        .transaction { $0.animation = nil }
        .contentShape(Rectangle())
        .onAlwaysHover { hovering in
            isHovering = hovering
        }
        .draggable("window:\(window.id)")
        .contextMenu {
            Button("Focus Window") { onFocus() }
            Button("Rename Window…") { onRename() }
            if hasCustomName {
                Button("Reset Custom Name") { onResetName() }
            }

            Divider()

            Menu("Move to Shelf") {
                shelfMenuItems
            }

            Divider()

            Button("Close Window", role: .destructive) {
                onClose()
            }
        }
    }

    @ViewBuilder
    private var shelfMenuItems: some View {
        ForEach(shelves) { shelf in
            Button {
                onAssignShelf(shelf.id)
            } label: {
                Label(
                    shelf.name,
                    systemImage: currentShelfID == shelf.id ? "checkmark.circle.fill" : shelf.iconName
                )
            }
        }
        if currentShelfID != nil {
            Divider()
            Button("Remove from Shelf") {
                onRemoveFromShelf()
            }
        }
        Divider()
        Button {
            onCreateShelf()
        } label: {
            Label("New Shelf…", systemImage: "plus")
        }
    }

    private var rowBackground: some View {
        let fill: Color
        let border: Color
        if isSelected {
            fill = accentColor.opacity(0.24)
            border = accentColor.opacity(0.60)
        } else if window.isFocused {
            fill = isHovering ? accentColor.opacity(0.22) : accentColor.opacity(0.13)
            border = isHovering ? accentColor.opacity(0.42) : accentColor.opacity(0.22)
        } else if isHovering {
            fill = Color.primary.opacity(0.11)
            border = Color.primary.opacity(0.14)
        } else {
            fill = Color.clear
            border = Color.clear
        }

        return RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(fill)
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(border, lineWidth: 1)
            )
    }
}
