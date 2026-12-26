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

    func captureIfNeeded(for windows: [LiveWindow], enabled: Bool, force: Bool = false) {
        refreshPermissionStatus()
        guard enabled else {
            if !thumbnails.isEmpty { thumbnails.removeAll() }
            return
        }
        guard isScreenRecordingGranted else { return }
        guard !isCapturing else { return }

        let targetIDs = Set(windows.filter { !$0.isAppHidden }.compactMap(\.cgWindowID))
        guard !targetIDs.isEmpty else {
            thumbnails.removeAll()
            return
        }

        let hasMissing = !targetIDs.isSubset(of: Set(thumbnails.keys))
        if !force && !hasMissing && Date().timeIntervalSince(lastCaptureTime) < 2.0 {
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

            await withTaskGroup(of: (CGWindowID, NSImage)?.self) { group in
                for scWindow in matches {
                    let frame = scWindow.frame
                    guard frame.width >= 50, frame.height >= 50 else { continue }
                    let wid = scWindow.windowID

                    group.addTask {
                        let filter = SCContentFilter(desktopIndependentWindow: scWindow)
                        let (targetWidth, targetHeight) = scaledDimensions(
                            width: frame.width,
                            height: frame.height,
                            maxWidth: 240,
                            maxHeight: 150
                        )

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
                            let image = NSImage(
                                cgImage: cgImage,
                                size: NSSize(width: targetWidth, height: targetHeight)
                            )
                            return (wid, image)
                        } catch {
                            return nil
                        }
                    }
                }

                for await pair in group {
                    if let (wid, image) = pair {
                        results[wid] = image
                    }
                }
            }
        } catch {
            // Fall through to SkyLight hardware capture fallback below.
        }

        // Fall back to SkyLight hardware capture for off-Space windows missed by ScreenCaptureKit.
        let missingIDs = targetIDs.subtracting(results.keys)
        for wid in missingIDs {
            guard let rawImage = SkyLightBridge.captureWindowImage(windowID: wid),
                  rawImage.width >= 50,
                  rawImage.height >= 50 else {
                continue
            }
            let (targetWidth, targetHeight) = scaledDimensions(
                width: CGFloat(rawImage.width),
                height: CGFloat(rawImage.height),
                maxWidth: 240,
                maxHeight: 150
            )
            results[wid] = NSImage(
                cgImage: rawImage,
                size: NSSize(width: targetWidth, height: targetHeight)
            )
        }

        return results
    }

    nonisolated private static func scaledDimensions(
        width: CGFloat,
        height: CGFloat,
        maxWidth: CGFloat,
        maxHeight: CGFloat
    ) -> (Int, Int) {
        let aspect = width / max(height, 1)
        if aspect >= maxWidth / maxHeight {
            return (Int(maxWidth), max(1, Int((maxWidth / aspect).rounded())))
        }
        return (max(1, Int((maxHeight * aspect).rounded())), Int(maxHeight))
    }
}
