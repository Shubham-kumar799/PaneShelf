import Foundation
import PaneShelfCore
import SwiftUI

@MainActor
final class AppSettings: ObservableObject {
    private let defaults: UserDefaults

    private enum Keys {
        static let settingsSchemaVersion = "settingsSchemaVersion"
        static let sidebarEdge = "sidebarEdge"
        static let presentationMode = "presentationMode"
        static let displayTargeting = "displayTargeting"
        static let groupingMode = "groupingMode"
        static let sidebarWidth = "sidebarWidth"
        static let autoHideDelay = "autoHideDelay"
        static let edgeHoverEnabled = "edgeHoverEnabled"
        static let toggleSidebarShortcut = "toggleSidebarShortcut"
        static let appearanceMode = "appearanceMode"
        static let accentPresetID = "accentPresetID"
        static let rowDensity = "rowDensity"
        static let showThumbnails = "showThumbnails"
        static let showAllSpaces = "showAllSpaces"
        static let launchAtLogin = "launchAtLogin"
    }

    private struct StoredShortcut: Codable {
        var shortcut: HotKeyShortcut?
    }

    private static let currentSchemaVersion = 3

    @Published var sidebarEdge: SidebarEdge {
        didSet { defaults.set(sidebarEdge.rawValue, forKey: Keys.sidebarEdge) }
    }

    @Published var presentationMode: SidebarPresentationMode {
        didSet { defaults.set(presentationMode.rawValue, forKey: Keys.presentationMode) }
    }

    @Published var displayTargeting: DisplayTargetingMode {
        didSet { defaults.set(displayTargeting.rawValue, forKey: Keys.displayTargeting) }
    }

    @Published var groupingMode: GroupingMode {
        didSet { defaults.set(groupingMode.rawValue, forKey: Keys.groupingMode) }
    }

    @Published var sidebarWidth: Double {
        didSet {
            let clamped = min(max(sidebarWidth, 220), 420)
            if clamped != sidebarWidth {
                sidebarWidth = clamped
                return
            }
            defaults.set(clamped, forKey: Keys.sidebarWidth)
        }
    }

    @Published var autoHideDelay: Double {
        didSet {
            let clamped = min(max(autoHideDelay, 0.5), 10.0)
            if clamped != autoHideDelay {
                autoHideDelay = clamped
                return
            }
            defaults.set(clamped, forKey: Keys.autoHideDelay)
        }
    }

    @Published var edgeHoverEnabled: Bool {
        didSet {
            if !edgeHoverEnabled && !SidebarTriggerPolicy.canDisableEdgeHover(toggleShortcut: toggleSidebarShortcut) {
                edgeHoverEnabled = true
                return
            }
            defaults.set(edgeHoverEnabled, forKey: Keys.edgeHoverEnabled)
        }
    }

    @Published var toggleSidebarShortcut: HotKeyShortcut? {
        didSet {
            if let shortcut = toggleSidebarShortcut, !shortcut.isValid {
                toggleSidebarShortcut = oldValue
                return
            }
            if toggleSidebarShortcut == nil && !SidebarTriggerPolicy.canClearToggleShortcut(edgeHoverEnabled: edgeHoverEnabled) {
                toggleSidebarShortcut = oldValue ?? .defaultToggleSidebar
                return
            }
            if let encoded = try? JSONEncoder().encode(StoredShortcut(shortcut: toggleSidebarShortcut)) {
                defaults.set(encoded, forKey: Keys.toggleSidebarShortcut)
            }
        }
    }

    var canDisableEdgeHover: Bool {
        SidebarTriggerPolicy.canDisableEdgeHover(toggleShortcut: toggleSidebarShortcut)
    }

    var canClearToggleShortcut: Bool {
        SidebarTriggerPolicy.canClearToggleShortcut(edgeHoverEnabled: edgeHoverEnabled)
    }

    @Published var appearanceMode: AppearanceMode {
        didSet { defaults.set(appearanceMode.rawValue, forKey: Keys.appearanceMode) }
    }

    @Published var accentPresetID: String {
        didSet { defaults.set(accentPresetID, forKey: Keys.accentPresetID) }
    }

    @Published var rowDensity: RowDensity {
        didSet { defaults.set(rowDensity.rawValue, forKey: Keys.rowDensity) }
    }

    @Published var showThumbnails: Bool {
        didSet { defaults.set(showThumbnails, forKey: Keys.showThumbnails) }
    }

    @Published var showAllSpaces: Bool {
        didSet { defaults.set(showAllSpaces, forKey: Keys.showAllSpaces) }
    }

    @Published var launchAtLogin: Bool {
        didSet {
            defaults.set(launchAtLogin, forKey: Keys.launchAtLogin)
            LaunchAtLoginManager.setEnabled(launchAtLogin)
        }
    }

    var accentColor: Color {
        AccentPreset.preset(for: accentPresetID).color
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        let storedSchema = defaults.integer(forKey: Keys.settingsSchemaVersion)
        if storedSchema < 2 {
            defaults.set(2.0, forKey: Keys.autoHideDelay)
            defaults.set(SidebarPresentationMode.autoHide.rawValue, forKey: Keys.presentationMode)
        } else if storedSchema < 3 {
            let existingDelay = defaults.object(forKey: Keys.autoHideDelay) as? Double
            if existingDelay == nil || abs((existingDelay ?? 0) - 3.0) < 0.001 {
                defaults.set(2.0, forKey: Keys.autoHideDelay)
            }
        }
        if storedSchema < Self.currentSchemaVersion {
            defaults.set(Self.currentSchemaVersion, forKey: Keys.settingsSchemaVersion)
        }

        self.sidebarEdge = SidebarEdge(rawValue: defaults.string(forKey: Keys.sidebarEdge) ?? "") ?? .left
        self.presentationMode = SidebarPresentationMode(rawValue: defaults.string(forKey: Keys.presentationMode) ?? "") ?? .autoHide
        self.displayTargeting = DisplayTargetingMode(rawValue: defaults.string(forKey: Keys.displayTargeting) ?? "") ?? .primary
        self.groupingMode = GroupingMode(rawValue: defaults.string(forKey: Keys.groupingMode) ?? "") ?? .byShelf

        let storedWidth = defaults.object(forKey: Keys.sidebarWidth) as? Double ?? 276
        self.sidebarWidth = min(max(storedWidth, 220), 420)

        let storedDelay = defaults.object(forKey: Keys.autoHideDelay) as? Double ?? 2.0
        self.autoHideDelay = min(max(storedDelay, 0.5), 10.0)

        let storedEdgeHover = defaults.object(forKey: Keys.edgeHoverEnabled) as? Bool ?? true
        let rawShortcut: HotKeyShortcut?
        if let data = defaults.data(forKey: Keys.toggleSidebarShortcut),
           let decoded = try? JSONDecoder().decode(StoredShortcut.self, from: data) {
            rawShortcut = decoded.shortcut
        } else {
            rawShortcut = .defaultToggleSidebar
        }
        let normalizedTriggers = SidebarTriggerPolicy.normalized(
            edgeHoverEnabled: storedEdgeHover,
            toggleShortcut: rawShortcut
        )
        self.edgeHoverEnabled = normalizedTriggers.edgeHoverEnabled
        self.toggleSidebarShortcut = normalizedTriggers.toggleShortcut

        self.appearanceMode = AppearanceMode(rawValue: defaults.string(forKey: Keys.appearanceMode) ?? "") ?? .system
        self.accentPresetID = defaults.string(forKey: Keys.accentPresetID) ?? AccentPreset.all[0].id
        self.rowDensity = RowDensity(rawValue: defaults.string(forKey: Keys.rowDensity) ?? "") ?? .comfortable
        self.showThumbnails = defaults.object(forKey: Keys.showThumbnails) as? Bool ?? false
        self.showAllSpaces = defaults.object(forKey: Keys.showAllSpaces) as? Bool ?? true
        self.launchAtLogin = LaunchAtLoginManager.isEnabled
    }
}
