import Foundation
import PaneShelfCore
import SwiftUI

@MainActor
final class AppSettings: ObservableObject {
    private let defaults: UserDefaults

    private enum Keys {
        static let sidebarEdge = "sidebarEdge"
        static let presentationMode = "presentationMode"
        static let displayTargeting = "displayTargeting"
        static let groupingMode = "groupingMode"
        static let sidebarWidth = "sidebarWidth"
        static let autoHideDelay = "autoHideDelay"
        static let windowGap = "windowGap"
        static let appearanceMode = "appearanceMode"
        static let accentPresetID = "accentPresetID"
        static let rowDensity = "rowDensity"
        static let showThumbnails = "showThumbnails"
        static let showAllSpaces = "showAllSpaces"
        static let showMinimizedWindows = "showMinimizedWindows"
        static let collapseMinimizesWindows = "collapseMinimizesWindows"
        static let enableTilingHotkeys = "enableTilingHotkeys"
        static let launchAtLogin = "launchAtLogin"
    }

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
            let clamped = min(max(autoHideDelay, 0.3), 5.0)
            if clamped != autoHideDelay {
                autoHideDelay = clamped
                return
            }
            defaults.set(clamped, forKey: Keys.autoHideDelay)
        }
    }

    @Published var windowGap: Double {
        didSet {
            let clamped = min(max(windowGap, 0), 24)
            if clamped != windowGap {
                windowGap = clamped
                return
            }
            defaults.set(clamped, forKey: Keys.windowGap)
        }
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

    @Published var showMinimizedWindows: Bool {
        didSet { defaults.set(showMinimizedWindows, forKey: Keys.showMinimizedWindows) }
    }

    @Published var collapseMinimizesWindows: Bool {
        didSet { defaults.set(collapseMinimizesWindows, forKey: Keys.collapseMinimizesWindows) }
    }

    @Published var enableTilingHotkeys: Bool {
        didSet { defaults.set(enableTilingHotkeys, forKey: Keys.enableTilingHotkeys) }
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

        self.sidebarEdge = SidebarEdge(rawValue: defaults.string(forKey: Keys.sidebarEdge) ?? "") ?? .left
        self.presentationMode = SidebarPresentationMode(rawValue: defaults.string(forKey: Keys.presentationMode) ?? "") ?? .lockedVisible
        self.displayTargeting = DisplayTargetingMode(rawValue: defaults.string(forKey: Keys.displayTargeting) ?? "") ?? .primary
        self.groupingMode = GroupingMode(rawValue: defaults.string(forKey: Keys.groupingMode) ?? "") ?? .byShelf

        let storedWidth = defaults.object(forKey: Keys.sidebarWidth) as? Double ?? 276
        self.sidebarWidth = min(max(storedWidth, 220), 420)

        let storedDelay = defaults.object(forKey: Keys.autoHideDelay) as? Double ?? 1.2
        self.autoHideDelay = min(max(storedDelay, 0.3), 5.0)

        let storedGap = defaults.object(forKey: Keys.windowGap) as? Double ?? 8
        self.windowGap = min(max(storedGap, 0), 24)

        self.appearanceMode = AppearanceMode(rawValue: defaults.string(forKey: Keys.appearanceMode) ?? "") ?? .system
        self.accentPresetID = defaults.string(forKey: Keys.accentPresetID) ?? AccentPreset.all[0].id
        self.rowDensity = RowDensity(rawValue: defaults.string(forKey: Keys.rowDensity) ?? "") ?? .comfortable
        self.showThumbnails = defaults.object(forKey: Keys.showThumbnails) as? Bool ?? false
        self.showAllSpaces = defaults.object(forKey: Keys.showAllSpaces) as? Bool ?? true
        self.showMinimizedWindows = defaults.object(forKey: Keys.showMinimizedWindows) as? Bool ?? true
        self.collapseMinimizesWindows = defaults.object(forKey: Keys.collapseMinimizesWindows) as? Bool ?? false
        self.enableTilingHotkeys = defaults.object(forKey: Keys.enableTilingHotkeys) as? Bool ?? true
        self.launchAtLogin = LaunchAtLoginManager.isEnabled
    }
}
