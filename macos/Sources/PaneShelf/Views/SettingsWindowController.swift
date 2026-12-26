import AppKit
import Combine
import SwiftUI

@MainActor
final class SettingsWindowController {
    private let settings: AppSettings
    private let windowMonitor: WindowMonitor
    private let thumbnailService: ThumbnailService
    private let updateManager: UpdateManager
    private let onShortcutRecordingChanged: ((Bool) -> Void)?
    var onOpened: (() -> Void)?
    private var window: NSWindow?
    private var cancellables: Set<AnyCancellable> = []

    var isOpen: Bool {
        window?.isVisible ?? false
    }

    init(
        settings: AppSettings,
        windowMonitor: WindowMonitor,
        thumbnailService: ThumbnailService,
        updateManager: UpdateManager,
        onShortcutRecordingChanged: ((Bool) -> Void)? = nil
    ) {
        self.settings = settings
        self.windowMonitor = windowMonitor
        self.thumbnailService = thumbnailService
        self.updateManager = updateManager
        self.onShortcutRecordingChanged = onShortcutRecordingChanged

        settings.$appearanceMode
            .dropFirst()
            .sink { [weak self] mode in
                self?.applyAppearance(mode)
            }
            .store(in: &cancellables)
    }

    func show() {
        if let window {
            applyAppearance(settings.appearanceMode)
            NSApp.activate()
            window.makeKeyAndOrderFront(nil)
            onOpened?()
            return
        }

        let view = SettingsView(
            settings: settings,
            windowMonitor: windowMonitor,
            thumbnailService: thumbnailService,
            updateManager: updateManager,
            onShortcutRecordingChanged: onShortcutRecordingChanged
        )
        let hostingController = NSHostingController(rootView: view)
        let window = NSWindow(contentViewController: hostingController)
        window.title = "PaneShelf Settings"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.center()
        self.window = window
        applyAppearance(settings.appearanceMode)

        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        onOpened?()
    }

    private func applyAppearance(_ mode: AppearanceMode) {
        NSApp.appearance = mode.nsAppearance
        guard let window else { return }
        window.appearance = mode.nsAppearance
        window.contentView?.appearance = nil
        window.viewsNeedDisplay = true
        window.contentView?.needsLayout = true
        window.contentView?.needsDisplay = true
        window.invalidateShadow()
        window.displayIfNeeded()
    }
}
