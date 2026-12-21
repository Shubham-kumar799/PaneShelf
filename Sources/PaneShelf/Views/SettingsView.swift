import PaneShelfCore
import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var windowMonitor: WindowMonitor
    @ObservedObject var thumbnailService: ThumbnailService

    var body: some View {
        TabView {
            generalTab
                .tabItem {
                    Label("General", systemImage: "sidebar.left")
                }

            appearanceTab
                .tabItem {
                    Label("Appearance", systemImage: "paintbrush")
                }

            behaviorTab
                .tabItem {
                    Label("Behavior & Tiling", systemImage: "rectangle.split.2x2")
                }

            permissionsTab
                .tabItem {
                    Label("Permissions & About", systemImage: "checkmark.shield")
                }
        }
        .padding(16)
        .frame(width: 500, height: 390)
        .preferredColorScheme(settings.appearanceMode.colorScheme)
    }

    private var generalTab: some View {
        Form {
            Picker("Sidebar Edge", selection: $settings.sidebarEdge) {
                ForEach(SidebarEdge.allCases) { edge in
                    Text(edge.displayName).tag(edge)
                }
            }
            .pickerStyle(.segmented)

            Picker("Presentation Mode", selection: $settings.presentationMode) {
                ForEach(SidebarPresentationMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }

            Picker("Display Targeting", selection: $settings.displayTargeting) {
                ForEach(DisplayTargetingMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }

            Picker("Default Grouping", selection: $settings.groupingMode) {
                ForEach(GroupingMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }

            HStack {
                Text("Sidebar Width")
                Slider(value: $settings.sidebarWidth, in: 220...420, step: 4)
                Text("\(Int(settings.sidebarWidth)) px")
                    .font(.system(.body, design: .monospaced))
                    .frame(width: 56, alignment: .trailing)
            }

            Toggle("Launch PaneShelf at login", isOn: $settings.launchAtLogin)
        }
        .formStyle(.grouped)
    }

    private var appearanceTab: some View {
        Form {
            Picker("Theme", selection: $settings.appearanceMode) {
                ForEach(AppearanceMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            Picker("Row Density", selection: $settings.rowDensity) {
                ForEach(RowDensity.allCases) { density in
                    Text(density.displayName).tag(density)
                }
            }
            .pickerStyle(.segmented)

            VStack(alignment: .leading, spacing: 8) {
                Text("Accent Color")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                    ForEach(AccentPreset.all) { preset in
                        let selected = settings.accentPresetID == preset.id
                        Button {
                            settings.accentPresetID = preset.id
                        } label: {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(preset.color)
                                    .frame(width: 14, height: 14)
                                Text(preset.name)
                                    .font(.system(size: 11))
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 4)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(selected ? preset.color.opacity(0.18) : Color.primary.opacity(0.04))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .strokeBorder(selected ? preset.color : Color.clear, lineWidth: 1)
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.vertical, 4)

            Toggle("Show live window preview thumbnails", isOn: $settings.showThumbnails)
                .onChange(of: settings.showThumbnails) { _, enabled in
                    if enabled && !thumbnailService.isScreenRecordingGranted {
                        thumbnailService.requestPermission()
                    }
                }
            if settings.showThumbnails && !thumbnailService.isScreenRecordingGranted {
                Text("Grant Screen Recording permission in Permissions & About to enable previews.")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .formStyle(.grouped)
    }

    private var behaviorTab: some View {
        Form {
            HStack {
                Text("Auto-Hide Delay")
                Slider(value: $settings.autoHideDelay, in: 0.3...5.0, step: 0.1)
                Text(String(format: "%.1fs", settings.autoHideDelay))
                    .font(.system(.body, design: .monospaced))
                    .frame(width: 48, alignment: .trailing)
            }

            HStack {
                Text("Window Tile Gap")
                Slider(value: $settings.windowGap, in: 0...24, step: 2)
                Text("\(Int(settings.windowGap)) px")
                    .font(.system(.body, design: .monospaced))
                    .frame(width: 56, alignment: .trailing)
            }

            Toggle("Show windows from all Spaces", isOn: $settings.showAllSpaces)
            Toggle("Show minimized & hidden windows (dimmed)", isOn: $settings.showMinimizedWindows)
            Toggle("Collapsing a group minimizes its windows", isOn: $settings.collapseMinimizesWindows)
            Toggle("Enable global tiling hotkeys (⌃⌥ + Arrows / ↩ / C)", isOn: $settings.enableTilingHotkeys)

            Section("Shortcuts Reference") {
                LabeledContent("Toggle / Focus Sidebar", value: "⌥S")
                LabeledContent("Show Desktop / Restore", value: "⌃⌥D")
                LabeledContent("Tile Halves", value: "⌃⌥← → ↑ ↓")
                LabeledContent("Maximize / Center", value: "⌃⌥↩ / ⌃⌥C")
            }
        }
        .formStyle(.grouped)
    }

    private var permissionsTab: some View {
        Form {
            Section("Permissions") {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Accessibility")
                            .font(.headline)
                        Text("Required to list, focus, minimize, and tile windows (under Device Control / System & App Protection Override on macOS 27).")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if windowMonitor.isAccessibilityGranted {
                        Label("Granted", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        Button("Grant…") {
                            windowMonitor.requestAccessibilityPermission()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Screen Recording")
                            .font(.headline)
                        Text("Optional — enables live thumbnails and instant titles for windows on unvisited Spaces.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if thumbnailService.isScreenRecordingGranted {
                        Label("Granted", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        Button("Enable…") {
                            thumbnailService.requestPermission()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }

                Button("Re-check Permissions") {
                    windowMonitor.refresh()
                    thumbnailService.refreshPermissionStatus()
                }
            }

            Section("About PaneShelf") {
                LabeledContent("Version", value: "1.0.0")
                LabeledContent("Architecture", value: "Native Swift · SwiftUI · AppKit")
                Text("Lightweight menu bar window manager with custom project shelves, non-activating sidebar, and sidebar-aware tiling.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
