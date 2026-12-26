import AppKit
import Combine
import Foundation
import Sparkle

@MainActor
final class UpdateManager: ObservableObject {
    private var updaterController: SPUStandardUpdaterController?
    private var cancellables: Set<AnyCancellable> = []

    @Published private(set) var canCheckForUpdates = false
    @Published private(set) var isConfigured = false

    var automaticallyChecksForUpdates: Bool {
        get { updaterController?.updater.automaticallyChecksForUpdates ?? false }
        set {
            updaterController?.updater.automaticallyChecksForUpdates = newValue
            objectWillChange.send()
        }
    }

    init() {
        let publicKey = (Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let configured = !publicKey.isEmpty && !publicKey.contains("PLACEHOLDER")
        self.isConfigured = configured

        let controller = SPUStandardUpdaterController(
            startingUpdater: configured,
            updaterDelegate: nil,
            userDriverDelegate: nil
        )
        self.updaterController = controller

        if configured {
            controller.updater.publisher(for: \.canCheckForUpdates)
                .receive(on: RunLoop.main)
                .assign(to: &$canCheckForUpdates)
        } else {
            self.canCheckForUpdates = false
        }
    }

    func checkForUpdates() {
        guard isConfigured else { return }
        NSApp.activate()
        updaterController?.checkForUpdates(nil)
    }
}
