import AppKit
import PaneShelfCore
import SwiftUI

struct ShelfSectionView: View {
    let section: WindowSection
    @ObservedObject var viewModel: WorkspaceViewModel
    @ObservedObject var settings: AppSettings
    @ObservedObject var thumbnailService: ThumbnailService
    let isSearchActive: Bool

    @State private var isHeaderHovering = false
    @State private var isDropTargeted = false

    init(section: WindowSection, viewModel: WorkspaceViewModel, isSearchActive: Bool) {
        self.section = section
        self._viewModel = ObservedObject(wrappedValue: viewModel)
        self._settings = ObservedObject(wrappedValue: viewModel.settings)
        self._thumbnailService = ObservedObject(wrappedValue: viewModel.thumbnailService)
        self.isSearchActive = isSearchActive
    }

    private var accent: Color {
        Color(hex: section.colorHex)
    }

    private var showsWindows: Bool {
        !section.isCollapsed || isSearchActive
    }

    private var acceptsDrops: Bool {
        if case .app = section.kind { return false }
        return true
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            sectionHeader
                .contentShape(Rectangle())
                .onAlwaysHover { hovering in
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

            if showsWindows {
                if section.windows.isEmpty {
                    emptyRow
                } else {
                    ForEach(section.windows) { window in
                        WindowRowView(
                            window: window,
                            appIcon: viewModel.windowMonitor.icon(for: window.bundleIdentifier, pid: window.pid),
                            thumbnail: settings.showThumbnails
                                ? window.cgWindowID.flatMap { thumbnailService.thumbnails[$0] }
                                : nil,
                            displayName: viewModel.displayName(for: window),
                            displaySubtitle: viewModel.displaySubtitle(for: window),
                            hasCustomName: viewModel.customName(for: window) != nil,
                            isSelected: viewModel.selectedWindowID == window.id,
                            accentColor: settings.accentColor,
                            density: settings.rowDensity,
                            shelves: viewModel.allShelves,
                            currentShelfID: viewModel.shelfID(for: window),
                            onFocus: { viewModel.focus(window) },
                            onRename: { viewModel.presentRenameWindow(window) },
                            onResetName: { viewModel.resetWindowName(for: window) },
                            onClose: { viewModel.close(window) },
                            onAssignShelf: { shelfID in viewModel.assignWindow(window, toShelfID: shelfID) },
                            onRemoveFromShelf: { viewModel.removeWindowFromShelf(window) },
                            onCreateShelf: { viewModel.presentCreateShelf() }
                        )
                    }
                }
            }
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isDropTargeted ? accent.opacity(0.10) : Color.clear)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(isDropTargeted ? accent : Color.clear, lineWidth: 1.5)
                )
        )
        .contentShape(Rectangle())
        .dropDestination(for: String.self) { items, _ in
            guard acceptsDrops else { return false }
            return viewModel.handleDrop(payloads: items, onSection: section)
        } isTargeted: { targeted in
            isDropTargeted = acceptsDrops && targeted
        }
        .padding(.horizontal, 4)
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
                .foregroundStyle(.primary)
                .lineLimit(1)

            Text("\(section.totalCount)")
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(Capsule().fill(Color.primary.opacity(0.07)))

            Spacer(minLength: 4)

            if case .shelf(let shelf) = section.kind {
                Menu {
                    Button("Edit Shelf…") {
                        viewModel.presentEditShelf(shelf)
                    }
                    Button("Delete Shelf", role: .destructive) {
                        viewModel.deleteShelf(shelf)
                    }
                } label: {
                    Image(systemName: "ellipsis")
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
                .help("Shelf Options")
                .opacity(isHeaderHovering ? 1 : 0)
                .allowsHitTesting(isHeaderHovering)
                .transaction { $0.animation = nil }
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isHeaderHovering ? Color.primary.opacity(0.06) : Color.clear)
        )
        .transaction { $0.animation = nil }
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
