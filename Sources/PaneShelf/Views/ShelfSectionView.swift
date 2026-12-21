import AppKit
import PaneShelfCore
import SwiftUI

struct ShelfSectionView: View {
    let section: WindowSection
    @ObservedObject var viewModel: WorkspaceViewModel
    let isSearchActive: Bool

    @State private var isHeaderHovering = false
    @State private var isDropTargeted = false

    private var accent: Color {
        Color(hex: section.colorHex)
    }

    private var showsWindows: Bool {
        !section.isCollapsed || isSearchActive
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            sectionHeader
                .contentShape(Rectangle())
                .onHover { hovering in
                    isHeaderHovering = hovering
                }
                .onTapGesture {
                    if case .unassigned = section.kind {
                        return
                    }
                    viewModel.toggleSectionCollapsed(section)
                }
                .contextMenu {
                    sectionContextMenu
                }
                .modifier(OptionalShelfDraggable(section: section))
                .dropDestination(for: String.self) { items, _ in
                    viewModel.handleDrop(payloads: items, onSection: section)
                } isTargeted: { targeted in
                    isDropTargeted = targeted
                }

            if showsWindows {
                if section.windows.isEmpty {
                    emptyRow
                        .dropDestination(for: String.self) { items, _ in
                            viewModel.handleDrop(payloads: items, onSection: section)
                        } isTargeted: { targeted in
                            isDropTargeted = targeted
                        }
                } else {
                    ForEach(section.windows) { window in
                        WindowRowView(
                            window: window,
                            appIcon: viewModel.windowMonitor.icon(for: window.bundleIdentifier, pid: window.pid),
                            thumbnail: viewModel.settings.showThumbnails
                                ? window.cgWindowID.flatMap { viewModel.thumbnailService.thumbnails[$0] }
                                : nil,
                            isSelected: viewModel.selectedWindowID == window.id,
                            accentColor: viewModel.settings.accentColor,
                            density: viewModel.settings.rowDensity,
                            shelves: viewModel.allShelves,
                            currentShelfID: viewModel.shelfID(for: window),
                            onFocus: { viewModel.focus(window) },
                            onToggleMinimized: { viewModel.toggleMinimized(window) },
                            onClose: { viewModel.close(window) },
                            onTile: { position in viewModel.tile(window, position: position) },
                            onAssignShelf: { shelfID in viewModel.assignWindow(window, toShelfID: shelfID) },
                            onRemoveFromShelf: { viewModel.removeWindowFromShelf(window) },
                            onPopoverVisibilityChanged: { open in viewModel.setPopoverOpen(open) }
                        )
                    }
                }
            }
        }
        .padding(.horizontal, 8)
    }

    private var sectionHeader: some View {
        HStack(spacing: 6) {
            if case .unassigned = section.kind {
                Image(systemName: section.iconName)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 14)
            } else {
                Image(systemName: showsWindows ? "chevron.down" : "chevron.right")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 10)

                headerBadgeIcon
            }

            Text(section.title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(section.allMinimizedOrHidden ? .secondary : .primary)
                .lineLimit(1)

            Text("\(section.totalCount)")
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(Capsule().fill(Color.primary.opacity(0.07)))

            Spacer(minLength: 4)

            if (isHeaderHovering || section.allMinimizedOrHidden) && !section.windows.isEmpty {
                HStack(spacing: 2) {
                    Button {
                        viewModel.toggleSectionHidden(section)
                    } label: {
                        Image(systemName: section.allMinimizedOrHidden ? "eye.slash" : "eye")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(section.allMinimizedOrHidden ? .orange : .secondary)
                            .frame(width: 20, height: 20)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(Color.primary.opacity(0.07))
                            )
                    }
                    .buttonStyle(.plain)
                    .help(section.allMinimizedOrHidden ? "Show Group" : "Minimize Group")

                    Menu {
                        ForEach(GroupTileLayout.allCases) { layout in
                            Button {
                                viewModel.tileSection(section, layout: layout)
                            } label: {
                                Label(layout.displayName, systemImage: layout.symbolName)
                            }
                        }
                        Divider()
                        Button {
                            viewModel.showOnlySection(section)
                        } label: {
                            Label("Show Only (Focus Mode)", systemImage: "viewfinder")
                        }
                    } label: {
                        Image(systemName: "rectangle.3.group")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 20, height: 20)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(Color.primary.opacity(0.07))
                            )
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("Tile or Focus Group")
                }
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isDropTargeted ? accent.opacity(0.20) : (isHeaderHovering ? Color.primary.opacity(0.04) : Color.clear))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(isDropTargeted ? accent : Color.clear, lineWidth: 1.5)
                )
        )
    }

    @ViewBuilder
    private var headerBadgeIcon: some View {
        switch section.kind {
        case .shelf(let shelf):
            Image(systemName: shelf.iconName)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 18, height: 18)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Color(hex: shelf.colorHex))
                )
        case .app(let bundleID, _, let samplePID):
            Image(nsImage: viewModel.windowMonitor.icon(for: bundleID, pid: samplePID))
                .resizable()
                .interpolation(.high)
                .frame(width: 16, height: 16)
        case .unassigned:
            EmptyView()
        }
    }

    private var emptyRow: some View {
        Text(dropHintText)
            .font(.system(size: 11))
            .foregroundStyle(.tertiary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(
                        isDropTargeted ? accent : Color.primary.opacity(0.08),
                        style: StrokeStyle(lineWidth: 1, dash: [4, 3])
                    )
            )
    }

    private var dropHintText: String {
        switch section.kind {
        case .shelf: return "Drag windows here"
        case .unassigned: return "All windows organized"
        case .app: return "No windows"
        }
    }

    @ViewBuilder
    private var sectionContextMenu: some View {
        if !section.windows.isEmpty {
            Button(section.allMinimizedOrHidden ? "Restore All Windows" : "Minimize All Windows") {
                viewModel.toggleSectionHidden(section)
            }
            Button("Show Only (Focus Mode)") {
                viewModel.showOnlySection(section)
            }
            Menu("Tile Group") {
                ForEach(GroupTileLayout.allCases) { layout in
                    Button {
                        viewModel.tileSection(section, layout: layout)
                    } label: {
                        Label(layout.displayName, systemImage: layout.symbolName)
                    }
                }
            }
            Divider()
        }

        if case .shelf(let shelf) = section.kind {
            Button("Edit Shelf…") {
                viewModel.presentEditShelf(shelf)
            }
            Button("Delete Shelf", role: .destructive) {
                viewModel.deleteShelf(shelf)
            }
        }
    }
}

private struct OptionalShelfDraggable: ViewModifier {
    let section: WindowSection

    @ViewBuilder
    func body(content: Content) -> some View {
        if case .shelf(let shelf) = section.kind {
            content.draggable("shelf:\(shelf.id.uuidString)")
        } else {
            content
        }
    }
}
