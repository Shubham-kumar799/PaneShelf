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
            .receive(on: RunLoop.main)
            .sink { [weak self] mode in
                self?.window?.appearance = mode.nsAppearance
            }
            .store(in: &cancellables)
    }

    func show() {
        if let window {
            window.appearance = settings.appearanceMode.nsAppearance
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
        window.appearance = settings.appearanceMode.nsAppearance
        self.window = window

        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }
}
