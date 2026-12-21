import PaneShelfCore
import SwiftUI

struct SidebarHeaderView: View {
    @ObservedObject var viewModel: WorkspaceViewModel
    @ObservedObject var settings: AppSettings
    @FocusState private var searchFieldFocused: Bool

    var body: some View {
        VStack(spacing: 10) {
            // Top bar: brand + quick actions
            HStack(spacing: 6) {
                HStack(spacing: 4) {
                    HeaderIconButton(
                        systemName: settings.sidebarEdge == .left ? "sidebar.left" : "sidebar.right",
                        helpText: "Hide Sidebar (⌥S)",
                        tint: settings.accentColor
                    ) {
                        viewModel.requestHideSidebar()
                    }
                    Text("PaneShelf")
                        .font(.system(size: 13, weight: .semibold))
                    Text("\(viewModel.totalOpenWindowCount)")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Color.primary.opacity(0.08)))
                }

                Spacer(minLength: 4)

                HeaderIconButton(
                    systemName: "plus",
                    helpText: "New Shelf",
                    tint: nil
                ) {
                    viewModel.presentCreateShelf()
                }

                HeaderIconButton(
                    systemName: viewModel.isDesktopHidden ? "macwindow.on.rectangle" : "menubar.dock.rectangle",
                    helpText: viewModel.isDesktopHidden ? "Restore Windows (⌃⌥D)" : "Show Desktop (⌃⌥D)",
                    tint: viewModel.isDesktopHidden ? settings.accentColor : nil
                ) {
                    viewModel.toggleShowDesktop()
                }

                HeaderIconButton(
                    systemName: settings.presentationMode == .lockedVisible ? "pin.fill" : "pin.slash",
                    helpText: settings.presentationMode == .lockedVisible ? "Switch to Auto-Hide" : "Lock Sidebar Visible",
                    tint: settings.presentationMode == .lockedVisible ? settings.accentColor : nil
                ) {
                    settings.presentationMode = (settings.presentationMode == .lockedVisible) ? .autoHide : .lockedVisible
                }

                HeaderIconButton(
                    systemName: "gearshape",
                    helpText: "Settings…",
                    tint: nil
                ) {
                    viewModel.onOpenSettings?()
                }
            }

            // Grouping mode segmented control
            Picker("Group By", selection: $settings.groupingMode) {
                ForEach(GroupingMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            // Search bar
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)

                TextField("Filter windows…", text: $viewModel.searchQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .focused($searchFieldFocused)

                if !viewModel.searchQuery.isEmpty {
                    Button {
                        viewModel.searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Clear search")
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(0.06))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(
                                searchFieldFocused ? settings.accentColor.opacity(0.55) : Color.primary.opacity(0.06),
                                lineWidth: 1
                            )
                    )
            )
            .onChange(of: viewModel.isSearchFocused) { _, focused in
                if searchFieldFocused != focused {
                    searchFieldFocused = focused
                }
            }
            .onChange(of: searchFieldFocused) { _, focused in
                if viewModel.isSearchFocused != focused {
                    viewModel.isSearchFocused = focused
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }
}

private struct HeaderIconButton: View {
    let systemName: String
    let helpText: String
    let tint: Color?
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(tint ?? .secondary)
                .frame(width: 24, height: 24)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isHovering ? Color.primary.opacity(0.10) : Color.clear)
                )
        }
        .buttonStyle(.plain)
        .help(helpText)
        .onHover { hovering in
            isHovering = hovering
        }
    }
}
