import AppKit
import CoreGraphics
import ScreenCaptureKit

@MainActor
final class ThumbnailService: ObservableObject {
    @Published private(set) var thumbnails: [CGWindowID: NSImage] = [:]
    @Published private(set) var isScreenRecordingGranted: Bool = CGPreflightScreenCaptureAccess()

    private var lastCaptureTime: Date = .distantPast
    private var isCapturing = false

    func refreshPermissionStatus() {
        isScreenRecordingGranted = CGPreflightScreenCaptureAccess()
    }

    func requestPermission() {
        let granted = CGRequestScreenCaptureAccess()
        isScreenRecordingGranted = granted
        if !granted {
            AccessibilityBridge.openScreenRecordingSettings()
        }
    }

    func clear() {
        thumbnails.removeAll()
    }

    func captureIfNeeded(for windows: [LiveWindow], enabled: Bool) {
        refreshPermissionStatus()
        guard enabled else {
            if !thumbnails.isEmpty { thumbnails.removeAll() }
            return
        }
        guard isScreenRecordingGranted else { return }
        guard !isCapturing else { return }
        guard Date().timeIntervalSince(lastCaptureTime) >= 2.0 else { return }

        let targetIDs = Set(windows.filter { !$0.isEffectivelyHidden }.compactMap(\.cgWindowID))
        guard !targetIDs.isEmpty else {
            thumbnails.removeAll()
            return
        }

        isCapturing = true
        lastCaptureTime = Date()

        Task {
            defer {
                self.isCapturing = false
            }
            let captured = await Self.captureThumbnails(for: targetIDs)
            var next: [CGWindowID: NSImage] = [:]
            for wid in targetIDs {
                if let fresh = captured[wid] {
                    next[wid] = fresh
                } else if let existing = self.thumbnails[wid] {
                    next[wid] = existing
                }
            }
            self.thumbnails = next
        }
    }

    nonisolated private static func captureThumbnails(for targetIDs: Set<CGWindowID>) async -> [CGWindowID: NSImage] {
        var results: [CGWindowID: NSImage] = [:]
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false)
            let matches = content.windows.filter { targetIDs.contains($0.windowID) }

            for scWindow in matches {
                let frame = scWindow.frame
                guard frame.width >= 50, frame.height >= 50 else { continue }

                let filter = SCContentFilter(desktopIndependentWindow: scWindow)
                let maxWidth: CGFloat = 240
                let maxHeight: CGFloat = 150
                let aspect = frame.width / max(frame.height, 1)
                let targetWidth: Int
                let targetHeight: Int
                if aspect >= maxWidth / maxHeight {
                    targetWidth = Int(maxWidth)
                    targetHeight = max(1, Int((maxWidth / aspect).rounded()))
                } else {
                    targetHeight = Int(maxHeight)
                    targetWidth = max(1, Int((maxHeight * aspect).rounded()))
                }

                let config = SCStreamConfiguration()
                config.width = targetWidth
                config.height = targetHeight
                config.scalesToFit = true
                config.showsCursor = false

                do {
                    let cgImage = try await SCScreenshotManager.captureImage(
                        contentFilter: filter,
                        configuration: config
                    )
                    results[scWindow.windowID] = NSImage(
                        cgImage: cgImage,
                        size: NSSize(width: targetWidth, height: targetHeight)
                    )
                } catch {
                    continue
                }
            }
        } catch {
            return [:]
        }
        return results
    }
}
