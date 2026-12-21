import AppKit
import PaneShelfCore
import SwiftUI

struct WindowRowView: View {
    let window: LiveWindow
    let appIcon: NSImage
    let thumbnail: NSImage?
    let isSelected: Bool
    let accentColor: Color
    let density: RowDensity
    let shelves: [ShelfDefinition]
    let currentShelfID: UUID?

    let onFocus: () -> Void
    let onToggleMinimized: () -> Void
    let onClose: () -> Void
    let onTile: (TilePosition) -> Void
    let onAssignShelf: (UUID) -> Void
    let onRemoveFromShelf: () -> Void
    let onPopoverVisibilityChanged: (Bool) -> Void

    @State private var isHovering = false
    @State private var showingTilePopover = false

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
                        .opacity(window.isEffectivelyHidden ? 0.5 : 1.0)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(window.displayTitle)
                            .font(.system(size: 12, weight: window.isFocused ? .semibold : .regular))
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .foregroundStyle(window.isEffectivelyHidden ? .secondary : .primary)

                        if let subtitle = window.subtitle {
                            Text(subtitle)
                                .font(.system(size: 10))
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .foregroundStyle(.tertiary)
                        } else if window.isEffectivelyHidden {
                            Text(window.isAppHidden ? "App Hidden" : "Minimized")
                                .font(.system(size: 10))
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

                if !window.isOnCurrentSpace && !isHovering && !showingTilePopover {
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

                if isHovering || showingTilePopover {
                    HStack(spacing: 2) {
                        Button {
                            showingTilePopover.toggle()
                        } label: {
                            Image(systemName: "rectangle.split.2x2")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(.secondary)
                                .frame(width: 20, height: 20)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(Color.primary.opacity(0.08))
                                )
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Tile Window")
                        .popover(isPresented: $showingTilePopover, arrowEdge: .trailing) {
                            TilePopoverView(accentColor: accentColor) { position in
                                showingTilePopover = false
                                onTile(position)
                            }
                        }

                        Button {
                            onToggleMinimized()
                        } label: {
                            Image(systemName: window.isEffectivelyHidden ? "arrow.up.left.and.arrow.down.right" : "minus")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .frame(width: 20, height: 20)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(Color.primary.opacity(0.08))
                                )
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(window.isEffectivelyHidden ? "Restore Window" : "Minimize Window")
                    }
                }
            }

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
                    .opacity(window.isEffectivelyHidden ? 0.45 : 1.0)
                    .onTapGesture {
                        onFocus()
                    }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, density.verticalPadding)
        .background(rowBackground)
        .contentShape(Rectangle())
        .opacity(window.isEffectivelyHidden ? 0.72 : 1.0)
        .onHover { hovering in
            isHovering = hovering
        }
        .onChange(of: showingTilePopover) { _, open in
            onPopoverVisibilityChanged(open)
        }
        .onDisappear {
            if showingTilePopover {
                onPopoverVisibilityChanged(false)
            }
        }
        .draggable("window:\(window.id)")
        .contextMenu {
            Button("Focus Window") { onFocus() }
            Button(window.isEffectivelyHidden ? "Restore Window" : "Minimize Window") {
                onToggleMinimized()
            }

            Divider()

            Menu("Tile") {
                ForEach(TilePosition.allCases) { position in
                    Button {
                        onTile(position)
                    } label: {
                        Label(position.displayName, systemImage: position.symbolName)
                    }
                }
            }

            Menu("Move to Shelf") {
                ForEach(shelves) { shelf in
                    Button {
                        onAssignShelf(shelf.id)
                    } label: {
                        HStack {
                            Text(shelf.name)
                            if currentShelfID == shelf.id {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
                if currentShelfID != nil {
                    Divider()
                    Button("Remove from Shelf") {
                        onRemoveFromShelf()
                    }
                }
            }

            Divider()

            Button("Close Window", role: .destructive) {
                onClose()
            }
        }
    }

    private var rowBackground: some View {
        let fill: Color
        if isSelected {
            fill = accentColor.opacity(0.22)
        } else if window.isFocused {
            fill = accentColor.opacity(0.11)
        } else if isHovering {
            fill = Color.primary.opacity(0.065)
        } else {
            fill = Color.clear
        }

        let border = isSelected ? accentColor.opacity(0.55) : Color.clear
        return RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(fill)
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(border, lineWidth: 1)
            )
    }
}
