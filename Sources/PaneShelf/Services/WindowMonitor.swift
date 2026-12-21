import AppKit
import ApplicationServices
import PaneShelfCore
import UniformTypeIdentifiers

private struct AppScanTarget {
    let pid: pid_t
    let appName: String
    let bundleIdentifier: String
    let isHidden: Bool
    let isFrontmost: Bool
}

private struct CGWindowEntry {
    let windowID: CGWindowID
    let pid: pid_t
    let title: String
    let bounds: CGRect
}

@MainActor
final class WindowMonitor: ObservableObject {
    @Published private(set) var windows: [LiveWindow] = []
    @Published private(set) var isAccessibilityGranted: Bool = false

    private let scanQueue = DispatchQueue(label: "com.paneshelf.window-monitor", qos: .userInitiated)
    private var refreshTimer: Timer?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var iconCache: [String: NSImage] = [:]
    private var isScanning = false
    private let ownPID = ProcessInfo.processInfo.processIdentifier

    init() {
        isAccessibilityGranted = AccessibilityBridge.isTrusted(prompt: false)
    }

    func start() {
        registerWorkspaceObservers()
        refreshTimer?.invalidate()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refresh()
            }
        }
        refresh()
    }

    func stop() {
        refreshTimer?.invalidate()
        refreshTimer = nil
        let center = NSWorkspace.shared.notificationCenter
        for observer in workspaceObservers {
            center.removeObserver(observer)
        }
        workspaceObservers.removeAll()
    }

    func requestAccessibilityPermission() {
        _ = AccessibilityBridge.isTrusted(prompt: true)
        AccessibilityBridge.openAccessibilitySettings()
        refresh()
    }

    func icon(for bundleIdentifier: String, pid: pid_t) -> NSImage {
        if let cached = iconCache[bundleIdentifier] {
            return cached
        }
        if let app = NSRunningApplication(processIdentifier: pid), let image = app.icon {
            iconCache[bundleIdentifier] = image
            return image
        }
        let fallback = NSWorkspace.shared.icon(for: .applicationBundle)
        return fallback
    }

    func refresh() {
        let trusted = AccessibilityBridge.isTrusted(prompt: false)
        if trusted != isAccessibilityGranted {
            isAccessibilityGranted = trusted
        }
        guard trusted else {
            if !windows.isEmpty {
                windows = []
            }
            return
        }
        guard !isScanning else { return }
        isScanning = true

        let frontmostPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let targets: [AppScanTarget] = NSWorkspace.shared.runningApplications.compactMap { app in
            guard app.activationPolicy == .regular,
                  app.processIdentifier != ownPID,
                  !app.isTerminated else {
                return nil
            }
            let bundleID = app.bundleIdentifier ?? "pid.\(app.processIdentifier)"
            let name = app.localizedName ?? bundleID
            return AppScanTarget(
                pid: app.processIdentifier,
                appName: name,
                bundleIdentifier: bundleID,
                isHidden: app.isHidden,
                isFrontmost: app.processIdentifier == frontmostPID
            )
        }

        scanQueue.async { [weak self] in
            let scanned = Self.scanWindows(targets: targets)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.isScanning = false
                    if self.windows != scanned {
                        self.windows = scanned
                    }
                }
            }
        }
    }

    private func registerWorkspaceObservers() {
        let center = NSWorkspace.shared.notificationCenter
        let names: [NSNotification.Name] = [
            NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification,
            NSWorkspace.didHideApplicationNotification,
            NSWorkspace.didUnhideApplicationNotification,
            NSWorkspace.activeSpaceDidChangeNotification
        ]

        for name in names {
            let observer = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.refresh()
                }
            }
            workspaceObservers.append(observer)
        }
    }

    nonisolated private static func scanWindows(targets: [AppScanTarget]) -> [LiveWindow] {
        let cgEntriesByPID = loadCGWindowEntriesByPID()
        var collected: [LiveWindow] = []

        for target in targets {
            let appElement = AXUIElementCreateApplication(target.pid)
            AXUIElementSetMessagingTimeout(appElement, 0.3)

            let focusedWindow = target.isFrontmost
                ? AccessibilityBridge.copyElementAttribute(appElement, kAXFocusedWindowAttribute)
                : nil

            let axWindows = AccessibilityBridge.copyElementsAttribute(appElement, kAXWindowsAttribute)
            let cgCandidates = cgEntriesByPID[target.pid] ?? []

            for (index, axWindow) in axWindows.enumerated() {
                let role = AccessibilityBridge.copyStringAttribute(axWindow, kAXRoleAttribute)
                if role != nil && role != kAXWindowRole {
                    continue
                }
                let subrole = AccessibilityBridge.copyStringAttribute(axWindow, kAXSubroleAttribute)
                if let subrole, subrole != kAXStandardWindowSubrole {
                    continue
                }

                let isMinimized = AccessibilityBridge.copyBoolAttribute(axWindow, kAXMinimizedAttribute) ?? false
                let position = AccessibilityBridge.copyPointAttribute(axWindow, kAXPositionAttribute) ?? .zero
                let size = AccessibilityBridge.copySizeAttribute(axWindow, kAXSizeAttribute) ?? .zero

                if !isMinimized && (size.width < 50 || size.height < 50) {
                    continue
                }

                let rawTitle = AccessibilityBridge.copyStringAttribute(axWindow, kAXTitleAttribute) ?? ""
                let rawDocument = AccessibilityBridge.copyStringAttribute(axWindow, kAXDocumentAttribute)
                let documentPath = normalizeDocumentPath(rawDocument)

                let rect = ScreenRect(
                    x: Double(position.x),
                    y: Double(position.y),
                    width: Double(size.width),
                    height: Double(size.height)
                )

                var wid = AccessibilityBridge.windowID(for: axWindow)
                if wid == nil {
                    wid = fallbackCGWindowID(
                        title: rawTitle,
                        rect: rect,
                        candidates: cgCandidates
                    )
                }

                let isFocused: Bool
                if let focusedWindow {
                    isFocused = CFEqual(axWindow, focusedWindow)
                } else {
                    isFocused = false
                }

                let stableID: String
                if let wid {
                    stableID = "\(target.pid)-\(wid)"
                } else {
                    let norm = WindowSignature.normalizeTitle(rawTitle).lowercased()
                    stableID = "\(target.pid)-idx-\(index)-\(norm)"
                }

                let signature = WindowSignature(
                    bundleIdentifier: target.bundleIdentifier,
                    title: rawTitle.isEmpty ? target.appName : rawTitle,
                    documentPath: documentPath
                )

                collected.append(
                    LiveWindow(
                        id: stableID,
                        pid: target.pid,
                        cgWindowID: wid,
                        appName: target.appName,
                        bundleIdentifier: target.bundleIdentifier,
                        title: rawTitle,
                        documentPath: documentPath,
                        frame: rect,
                        isMinimized: isMinimized,
                        isAppHidden: target.isHidden,
                        isFocused: isFocused,
                        signature: signature,
                        axElement: axWindow
                    )
                )
            }
        }

        return collected.sorted { lhs, rhs in
            if lhs.isFocused != rhs.isFocused { return lhs.isFocused }
            if lhs.appName != rhs.appName {
                return lhs.appName.localizedCaseInsensitiveCompare(rhs.appName) == .orderedAscending
            }
            return lhs.displayTitle.localizedCaseInsensitiveCompare(rhs.displayTitle) == .orderedAscending
        }
    }

    nonisolated private static func loadCGWindowEntriesByPID() -> [pid_t: [CGWindowEntry]] {
        let options: CGWindowListOption = [.optionAll, .excludeDesktopElements]
        guard let rawList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return [:]
        }

        var grouped: [pid_t: [CGWindowEntry]] = [:]
        for info in rawList {
            guard let pidNumber = info[kCGWindowOwnerPID as String] as? NSNumber,
                  let widNumber = info[kCGWindowNumber as String] as? NSNumber,
                  let boundsDict = info[kCGWindowBounds as String] as? [String: Any],
                  let bounds = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) else {
                continue
            }
            let pid = pid_t(pidNumber.int32Value)
            let wid = CGWindowID(widNumber.uint32Value)
            let title = info[kCGWindowName as String] as? String ?? ""
            grouped[pid, default: []].append(
                CGWindowEntry(windowID: wid, pid: pid, title: title, bounds: bounds)
            )
        }
        return grouped
    }

    nonisolated private static func fallbackCGWindowID(
        title: String,
        rect: ScreenRect,
        candidates: [CGWindowEntry]
    ) -> CGWindowID? {
        guard !candidates.isEmpty else { return nil }
        if !title.isEmpty, let exact = candidates.first(where: { $0.title == title }) {
            return exact.windowID
        }

        var bestMatch: CGWindowEntry?
        var bestScore = Double.greatestFiniteMagnitude
        for entry in candidates {
            let delta =
                abs(Double(entry.bounds.origin.x) - rect.origin.x) +
                abs(Double(entry.bounds.origin.y) - rect.origin.y) +
                abs(Double(entry.bounds.width) - rect.width) +
                abs(Double(entry.bounds.height) - rect.height)
            if delta < 12.0 && delta < bestScore {
                bestScore = delta
                bestMatch = entry
            }
        }
        return bestMatch?.windowID
    }

    nonisolated private static func normalizeDocumentPath(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        if raw.hasPrefix("file://"), let url = URL(string: raw) {
            return url.path
        }
        return raw
    }
}
