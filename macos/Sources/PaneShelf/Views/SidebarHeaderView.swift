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
                HStack(spacing: 6) {
                    HeaderIconButton(
                        systemName: settings.sidebarEdge == .left ? "sidebar.left" : "sidebar.right",
                        helpText: "Hide Sidebar (⌥S)",
                        tint: settings.accentColor,
                        badgeBackground: settings.accentColor.opacity(0.16)
                    ) {
                        viewModel.requestHideSidebar()
                    }
                    Text("PaneShelf")
                        .font(.system(size: 13, weight: .semibold))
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

            // Grouping mode segmented control with live accent highlight
            HStack(spacing: 2) {
                ForEach(GroupingMode.allCases) { mode in
                    let isActive = settings.groupingMode == mode
                    Button {
                        settings.groupingMode = mode
                    } label: {
                        Text(mode.displayName)
                            .font(.system(size: 11.5, weight: isActive ? .semibold : .medium))
                            .foregroundStyle(isActive ? Color.primary : Color.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(isActive ? settings.accentColor.opacity(0.22) : Color.clear)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .strokeBorder(
                                                isActive ? settings.accentColor.opacity(0.50) : Color.clear,
                                                lineWidth: 1
                                            )
                                    )
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(0.06))
            )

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
    var badgeBackground: Color? = nil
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
                        .fill(isHovering ? Color.primary.opacity(0.10) : (badgeBackground ?? Color.clear))
                )
                .transaction { $0.animation = nil }
        }
        .buttonStyle(.plain)
        .help(helpText)
        .onAlwaysHover(clippedToScrollViewport: false) { hovering in
            isHovering = hovering
        }
    }
}
