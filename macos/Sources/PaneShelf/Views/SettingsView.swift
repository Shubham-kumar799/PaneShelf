import PaneShelfCore
import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var windowMonitor: WindowMonitor
    @ObservedObject var thumbnailService: ThumbnailService
    @ObservedObject var updateManager: UpdateManager
    var onShortcutRecordingChanged: ((Bool) -> Void)? = nil

    private enum SettingsTab: Hashable {
        case general
        case appearance
        case behavior
        case permissions
    }

    @State private var selectedTab: SettingsTab = .general

    var body: some View {
        TabView(selection: $selectedTab) {
            generalTab
                .tabItem {
                    Label("General", systemImage: "sidebar.left")
                }
                .tag(SettingsTab.general)

            appearanceTab
                .tabItem {
                    Label("Appearance", systemImage: "paintbrush")
                }
                .tag(SettingsTab.appearance)

            behaviorTab
                .tabItem {
                    Label("Behavior", systemImage: "slider.horizontal.3")
                }
                .tag(SettingsTab.behavior)

            permissionsTab
                .tabItem {
                    Label("Permissions & About", systemImage: "checkmark.shield")
                }
                .tag(SettingsTab.permissions)
        }
        .id(settings.appearanceMode)
        .padding(16)
        .frame(width: 500, height: 450)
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
            Section("Opening the Sidebar") {
                Toggle("Slide in on screen edge hover", isOn: $settings.edgeHoverEnabled)
                    .disabled(settings.edgeHoverEnabled && !settings.canDisableEdgeHover)

                LabeledContent("Toggle Sidebar Shortcut") {
                    ShortcutRecorderView(
                        shortcut: $settings.toggleSidebarShortcut,
                        canClear: settings.canClearToggleShortcut,
                        onRecordingChanged: { recording in
                            onShortcutRecordingChanged?(recording)
                        }
                    )
                }

                Text(triggerPolicyHint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Auto-Hide Delay")
                    Slider(value: $settings.autoHideDelay, in: 0.5...10.0, step: 0.5)
                    Text(String(format: "%.1fs", settings.autoHideDelay))
                        .font(.system(.body, design: .monospaced))
                        .frame(width: 52, alignment: .trailing)
                }
                Text("Closes after the cursor leaves the panel with no interaction, or immediately when you click outside.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Toggle("Show windows from all Spaces", isOn: $settings.showAllSpaces)

            Section("Shortcuts Reference") {
                LabeledContent("Toggle / Focus Sidebar", value: settings.toggleSidebarShortcut?.displayString ?? "Not Set")
                LabeledContent("Filter Windows", value: "⌘F")
                LabeledContent("Navigate / Focus", value: "↑ ↓ / ↩")
            }
        }
        .formStyle(.grouped)
    }

    private var triggerPolicyHint: String {
        if !settings.canDisableEdgeHover {
            return "Set a toggle shortcut before turning off edge hover."
        }
        if !settings.canClearToggleShortcut {
            return "Turn on edge hover before clearing the shortcut."
        }
        return "Keep at least one reveal method enabled."
    }

    private var permissionsTab: some View {
        Form {
            Section("Permissions") {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Accessibility")
                            .font(.headline)
                        Text("Required to list and switch windows across Spaces (under Device Control / System & App Protection Override on macOS 27).")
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
                LabeledContent(
                    "Version",
                    value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
                )
                LabeledContent("Architecture", value: "Native Swift · SwiftUI · AppKit")
                Toggle(
                    "Automatically check for updates",
                    isOn: Binding(
                        get: { updateManager.automaticallyChecksForUpdates },
                        set: { updateManager.automaticallyChecksForUpdates = $0 }
                    )
                )
                .disabled(!updateManager.isConfigured)
                Button("Check for Updates…") {
                    updateManager.checkForUpdates()
                }
                .disabled(!updateManager.canCheckForUpdates)
                Text("Lightweight menu bar workspace switcher with custom shelves, persistent window names, and instant cross-Space jumping.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
