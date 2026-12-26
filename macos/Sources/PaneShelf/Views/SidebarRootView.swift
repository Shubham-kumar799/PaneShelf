import PaneShelfCore
import SwiftUI

struct SidebarRootView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var viewModel: WorkspaceViewModel
    @ObservedObject var settings: AppSettings
    @ObservedObject var windowMonitor: WindowMonitor
    @ObservedObject var thumbnailService: ThumbnailService

    init(viewModel: WorkspaceViewModel) {
        self._viewModel = ObservedObject(wrappedValue: viewModel)
        self._settings = ObservedObject(wrappedValue: viewModel.settings)
        self._windowMonitor = ObservedObject(wrappedValue: viewModel.windowMonitor)
        self._thumbnailService = ObservedObject(wrappedValue: viewModel.thumbnailService)
    }

    var body: some View {
        ZStack {
            VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow, state: .active)
                .ignoresSafeArea()

            // Midnight-navy / soft-light tinted glass matching PaneShelf's visual identity
            (colorScheme == .dark ? Color(hex: "#101420").opacity(0.84) : Color(hex: "#F5F7FC").opacity(0.84))
                .ignoresSafeArea()

            RadialGradient(
                colors: [
                    settings.accentColor.opacity(colorScheme == .dark ? 0.16 : 0.10),
                    Color.clear
                ],
                center: .top,
                startRadius: 10,
                endRadius: 260
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                SidebarHeaderView(viewModel: viewModel, settings: settings)

                Divider()
                    .opacity(0.5)

                if !windowMonitor.isAccessibilityGranted {
                    PermissionBannerView(
                        onGrantTapped: { windowMonitor.requestAccessibilityPermission() },
                        onRefreshTapped: { windowMonitor.refresh() }
                    )
                    .padding(10)
                }

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        if viewModel.sections.isEmpty {
                            emptyStateView
                        } else {
                            ForEach(viewModel.sections) { section in
                                ShelfSectionView(
                                    section: section,
                                    viewModel: viewModel,
                                    isSearchActive: !viewModel.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                )
                            }
                        }
                    }
                    .padding(.vertical, 10)
                }
                .reportHoverScrollViewport()

                Divider()
                    .opacity(0.45)

                footerBar
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .tint(settings.accentColor)
        .coordinateSpace(name: HoverCoordinateSpace.name)
        .overlay(alignment: edgeBorderAlignment) {
            Rectangle()
                .fill(colorScheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.09))
                .frame(width: 1)
                .ignoresSafeArea()
        }
        .sheet(item: $viewModel.shelfSheetMode) { mode in
            ShelfEditorSheet(
                mode: mode,
                onCancel: { viewModel.shelfSheetMode = nil },
                onSave: { editing, name, colorHex, iconName in
                    viewModel.saveShelf(
                        editing: editing,
                        name: name,
                        colorHex: colorHex,
                        iconName: iconName
                    )
                }
            )
        }
        .sheet(item: $viewModel.renamingWindow) { window in
            RenameWindowSheet(
                window: window,
                currentCustomName: viewModel.customName(for: window),
                onCancel: { viewModel.renamingWindow = nil },
                onReset: { viewModel.resetWindowName(for: window) },
                onSave: { newName in
                    viewModel.saveWindowName(newName, for: window)
                }
            )
        }
    }

    private var edgeBorderAlignment: Alignment {
        settings.sidebarEdge == .left ? .trailing : .leading
    }

    private var emptyStateView: some View {
        VStack(spacing: 8) {
            Image(systemName: viewModel.searchQuery.isEmpty ? "macwindow.badge.plus" : "magnifyingglass")
                .font(.system(size: 24))
                .foregroundStyle(.tertiary)
            Text(viewModel.searchQuery.isEmpty ? "No open windows found" : "No matching windows")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
            if !viewModel.searchQuery.isEmpty {
                Button("Clear Filter") {
                    viewModel.searchQuery = ""
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
    }

    private var footerBar: some View {
        HStack(spacing: 6) {
            if let status = viewModel.statusMessage {
                Text(status)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(settings.accentColor)
                    .lineLimit(1)
                    .truncationMode(.tail)
            } else {
                Text("↑↓ Navigate · ↩ Focus · ⌥S Toggle")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Button {
                viewModel.refreshWindows()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Refresh Windows")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
    }
}

private struct ShelfEditorSheet: View {
    let mode: ShelfSheetMode
    let onCancel: () -> Void
    let onSave: (ShelfDefinition?, String, String, String) -> Void

    @State private var name: String
    @State private var colorHex: String
    @State private var iconName: String

    private var editingShelf: ShelfDefinition? {
        if case .edit(let shelf) = mode { return shelf }
        return nil
    }

    init(
        mode: ShelfSheetMode,
        onCancel: @escaping () -> Void,
        onSave: @escaping (ShelfDefinition?, String, String, String) -> Void
    ) {
        self.mode = mode
        self.onCancel = onCancel
        self.onSave = onSave

        switch mode {
        case .create:
            _name = State(initialValue: "")
            _colorHex = State(initialValue: AccentPreset.all[0].hex)
            _iconName = State(initialValue: ShelfIconOption.all[0].symbolName)
        case .edit(let shelf):
            _name = State(initialValue: shelf.name)
            _colorHex = State(initialValue: shelf.colorHex)
            _iconName = State(initialValue: shelf.iconName)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(editingShelf == nil ? "New Shelf" : "Edit Shelf")
                .font(.system(size: 14, weight: .semibold))

            VStack(alignment: .leading, spacing: 6) {
                Text("Name")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField("e.g. Client A, Deep Work, Launch", text: $name)
                    .textFieldStyle(.roundedBorder)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Color")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
                    ForEach(AccentPreset.all) { preset in
                        Button {
                            colorHex = preset.hex
                        } label: {
                            Circle()
                                .fill(preset.color)
                                .frame(width: 22, height: 22)
                                .overlay(
                                    Circle()
                                        .strokeBorder(Color.white, lineWidth: colorHex.caseInsensitiveCompare(preset.hex) == .orderedSame ? 2 : 0)
                                )
                                .shadow(color: colorHex.caseInsensitiveCompare(preset.hex) == .orderedSame ? preset.color.opacity(0.6) : .clear, radius: 3)
                        }
                        .buttonStyle(.plain)
                        .help(preset.name)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Icon")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
                    ForEach(ShelfIconOption.all) { option in
                        let isSelected = iconName == option.symbolName
                        Button {
                            iconName = option.symbolName
                        } label: {
                            Image(systemName: option.symbolName)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(isSelected ? .white : .primary)
                                .frame(width: 28, height: 28)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(isSelected ? Color(hex: colorHex) : Color.primary.opacity(0.06))
                                )
                        }
                        .buttonStyle(.plain)
                        .help(option.label)
                    }
                }
            }

            HStack {
                Spacer()
                Button("Cancel") {
                    onCancel()
                }
                .keyboardShortcut(.cancelAction)

                Button(editingShelf == nil ? "Create Shelf" : "Save Changes") {
                    let finalName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    onSave(editingShelf, finalName.isEmpty ? "Untitled Shelf" : finalName, colorHex, iconName)
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 4)
        }
        .padding(16)
        .frame(width: 256)
    }
}

private struct RenameWindowSheet: View {
    let window: LiveWindow
    let currentCustomName: String?
    let onCancel: () -> Void
    let onReset: () -> Void
    let onSave: (String) -> Void

    @State private var name: String
    @FocusState private var nameFieldFocused: Bool

    init(
        window: LiveWindow,
        currentCustomName: String?,
        onCancel: @escaping () -> Void,
        onReset: @escaping () -> Void,
        onSave: @escaping (String) -> Void
    ) {
        self.window = window
        self.currentCustomName = currentCustomName
        self.onCancel = onCancel
        self.onReset = onReset
        self.onSave = onSave
        _name = State(initialValue: currentCustomName ?? window.displayTitle)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Rename Window")
                .font(.system(size: 14, weight: .semibold))

            VStack(alignment: .leading, spacing: 5) {
                Text("Custom Name")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField("e.g. API Server, Docs, Refactor", text: $name)
                    .textFieldStyle(.roundedBorder)
                    .focused($nameFieldFocused)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("Original Window")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.tertiary)
                Text("\(window.appName) — \(window.displayTitle)")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .truncationMode(.middle)
            }

            HStack(spacing: 8) {
                if currentCustomName != nil {
                    Button("Reset") {
                        onReset()
                    }
                    .foregroundStyle(.secondary)
                }

                Spacer()

                Button("Cancel") {
                    onCancel()
                }
                .keyboardShortcut(.cancelAction)

                Button("Save") {
                    onSave(name)
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 4)
        }
        .padding(16)
        .frame(width: 280)
        .onAppear {
            DispatchQueue.main.async {
                nameFieldFocused = true
            }
        }
    }
}
