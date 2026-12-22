import AppKit
import Combine
import SwiftUI

@MainActor
final class SettingsWindowController {
    private let settings: AppSettings
    private let windowMonitor: WindowMonitor
    private let thumbnailService: ThumbnailService
    private var window: NSWindow?
    private var cancellables: Set<AnyCancellable> = []

    init(
        settings: AppSettings,
        windowMonitor: WindowMonitor,
        thumbnailService: ThumbnailService
    ) {
        self.settings = settings
        self.windowMonitor = windowMonitor
        self.thumbnailService = thumbnailService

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
            return
        }

        let view = SettingsView(
            settings: settings,
            windowMonitor: windowMonitor,
            thumbnailService: thumbnailService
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
