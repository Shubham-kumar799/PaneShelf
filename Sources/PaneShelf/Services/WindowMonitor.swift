import AppKit
import ApplicationServices
import PaneShelfCore
import ScreenCaptureKit
import UniformTypeIdentifiers

private struct AppScanTarget: Sendable {
    let pid: pid_t
    let appName: String
    let bundleIdentifier: String
    let isHidden: Bool
    let isFrontmost: Bool
}

private struct CGWindowEntry: Sendable {
    let windowID: CGWindowID
    let pid: pid_t
    let title: String
    let bounds: CGRect
    let layer: Int
    let alpha: Double
}

private struct CachedWindowInfo: @unchecked Sendable {
    let title: String
    let documentPath: String?
    let hasKnownTitle: Bool
    let axElement: AXUIElement?
}

@MainActor
final class WindowMonitor: ObservableObject {
    @Published private(set) var windows: [LiveWindow] = []
    @Published private(set) var isAccessibilityGranted: Bool = false

    private let scanQueue = DispatchQueue(label: "com.paneshelf.window-monitor", qos: .userInitiated)
    private var refreshTimer: Timer?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var iconCache: [String: NSImage] = [:]
    private var windowCache: [CGWindowID: CachedWindowInfo] = [:]
    private var scTitleCache: [CGWindowID: String] = [:]
    private var lastSCTitleFetch: Date = .distantPast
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

        // Only query ScreenCaptureKit titles if permission is already granted (never prompt).
        if CGPreflightScreenCaptureAccess() && Date().timeIntervalSince(lastSCTitleFetch) >= 3.0 {
            lastSCTitleFetch = Date()
            Task { [weak self] in
                let titles = await Self.fetchScreenCaptureTitles()
                guard let self, !titles.isEmpty else { return }
                self.scTitleCache = titles
            }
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

        let cacheSnapshot = windowCache
        let scTitlesSnapshot = scTitleCache

        scanQueue.async { [weak self] in
            let (scanned, updatedCache) = Self.scanWindows(
                targets: targets,
                cache: cacheSnapshot,
                scTitles: scTitlesSnapshot
            )
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.isScanning = false
                    self.windowCache = updatedCache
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

    nonisolated private static func fetchScreenCaptureTitles() async -> [CGWindowID: String] {
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false)
            var result: [CGWindowID: String] = [:]
            for window in content.windows {
                let title = (window.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if !title.isEmpty {
                    result[window.windowID] = title
                }
            }
            return result
        } catch {
            return [:]
        }
    }

    nonisolated private static func scanWindows(
        targets: [AppScanTarget],
        cache: [CGWindowID: CachedWindowInfo],
        scTitles: [CGWindowID: String]
    ) -> ([LiveWindow], [CGWindowID: CachedWindowInfo]) {
        let allCGEntries = loadCGWindowEntries()
        let cgEntriesByPID = Dictionary(grouping: allCGEntries, by: \.pid)
        let onScreenWindowIDs = loadOnScreenWindowIDs()
        let spaceMeta = SkyLightBridge.loadSpaceMetadata()
        let targetsByPID = Dictionary(uniqueKeysWithValues: targets.map { ($0.pid, $0) })

        var collected: [LiveWindow] = []
        var axSeenWindowIDs: Set<CGWindowID> = []
        var nextCache: [CGWindowID: CachedWindowInfo] = [:]

        // 1. AX scan for current-Space and minimized windows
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
                let trimmedTitle = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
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

                var isOnCurrentSpace = true
                var spaceLabel: String? = nil

                if let wid {
                    axSeenWindowIDs.insert(wid)
                    nextCache[wid] = CachedWindowInfo(
                        title: trimmedTitle,
                        documentPath: documentPath,
                        hasKnownTitle: !trimmedTitle.isEmpty,
                        axElement: axWindow
                    )

                    if !isMinimized, let meta = spaceMeta,
                       let wSpaces = SkyLightBridge.spaceIDs(for: wid), !wSpaces.isEmpty {
                        let onActive = wSpaces.contains(where: { meta.activeSpaceIDs.contains($0) })
                        if !onActive {
                            isOnCurrentSpace = false
                            spaceLabel = resolveSpaceLabel(spaceIDs: wSpaces, meta: meta)
                        }
                    }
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
                    title: trimmedTitle.isEmpty ? target.appName : trimmedTitle,
                    documentPath: documentPath
                )

                collected.append(
                    LiveWindow(
                        id: stableID,
                        pid: target.pid,
                        cgWindowID: wid,
                        appName: target.appName,
                        bundleIdentifier: target.bundleIdentifier,
                        title: trimmedTitle,
                        documentPath: documentPath,
                        frame: rect,
                        isMinimized: isMinimized,
                        isAppHidden: target.isHidden,
                        isFocused: isFocused,
                        isOnCurrentSpace: isOnCurrentSpace,
                        spaceLabel: spaceLabel,
                        hasKnownTitle: !trimmedTitle.isEmpty,
                        signature: signature,
                        axElement: axWindow
                    )
                )
            }
        }

        // 2. CoreGraphics scan to include windows living on other Desktops & Full-Screen Spaces
        var liveCGWindowIDs: Set<CGWindowID> = []
        for entry in allCGEntries {
            liveCGWindowIDs.insert(entry.windowID)

            if axSeenWindowIDs.contains(entry.windowID) {
                continue
            }
            guard let target = targetsByPID[entry.pid],
                  entry.layer == 0,
                  entry.alpha > 0.01 else {
                continue
            }

            let cached = cache[entry.windowID]
            let entryTitle = entry.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let scTitle = (scTitles[entry.windowID] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let wSpaces = SkyLightBridge.hasSpaceQuerySupport ? (SkyLightBridge.spaceIDs(for: entry.windowID) ?? []) : []

            if cached == nil {
                // Skip windows currently on screen that AX explicitly filtered out (e.g. non-standard dialogs/toolbars).
                if onScreenWindowIDs.contains(entry.windowID) {
                    continue
                }
                if entry.bounds.width < 120 || entry.bounds.height < 100 {
                    continue
                }
                if SkyLightBridge.hasSpaceQuerySupport {
                    if wSpaces.isEmpty {
                        continue
                    }
                    if let meta = spaceMeta, wSpaces.contains(where: { meta.activeSpaceIDs.contains($0) }) {
                        continue
                    }
                }
                let preliminaryTitle = !entryTitle.isEmpty ? entryTitle : scTitle
                if target.bundleIdentifier == "com.apple.finder" && preliminaryTitle.isEmpty {
                    continue
                }
            }

            let resolvedTitle: String
            if !entryTitle.isEmpty {
                resolvedTitle = entryTitle
            } else if !scTitle.isEmpty {
                resolvedTitle = scTitle
            } else if let cached, cached.hasKnownTitle, !cached.title.isEmpty {
                resolvedTitle = cached.title
            } else {
                resolvedTitle = ""
            }

            let hasKnownTitle = !resolvedTitle.isEmpty
            let documentPath = cached?.documentPath
            let spaceLabel = resolveSpaceLabel(spaceIDs: wSpaces, meta: spaceMeta)

            nextCache[entry.windowID] = CachedWindowInfo(
                title: resolvedTitle,
                documentPath: documentPath,
                hasKnownTitle: hasKnownTitle,
                axElement: cached?.axElement
            )

            let rect = ScreenRect(
                x: Double(entry.bounds.origin.x),
                y: Double(entry.bounds.origin.y),
                width: Double(entry.bounds.size.width),
                height: Double(entry.bounds.size.height)
            )

            let signature = WindowSignature(
                bundleIdentifier: target.bundleIdentifier,
                title: hasKnownTitle ? resolvedTitle : target.appName,
                documentPath: documentPath
            )

            collected.append(
                LiveWindow(
                    id: "\(target.pid)-\(entry.windowID)",
                    pid: target.pid,
                    cgWindowID: entry.windowID,
                    appName: target.appName,
                    bundleIdentifier: target.bundleIdentifier,
                    title: resolvedTitle,
                    documentPath: documentPath,
                    frame: rect,
                    isMinimized: false,
                    isAppHidden: target.isHidden,
                    isFocused: false,
                    isOnCurrentSpace: false,
                    spaceLabel: spaceLabel,
                    hasKnownTitle: hasKnownTitle,
                    signature: signature,
                    axElement: cached?.axElement
                )
            )
        }

        // 3. Prune closed windows from cache
        let validIDs = liveCGWindowIDs.union(axSeenWindowIDs)
        let prunedCache = nextCache.filter { validIDs.contains($0.key) }

        // 4. Deterministic sorting prevents rows jumping when switching focus between windows
        let sorted = collected.sorted { lhs, rhs in
            let appCmp = lhs.appName.localizedCaseInsensitiveCompare(rhs.appName)
            if appCmp != .orderedSame {
                return appCmp == .orderedAscending
            }
            let titleCmp = lhs.displayTitle.localizedCaseInsensitiveCompare(rhs.displayTitle)
            if titleCmp != .orderedSame {
                return titleCmp == .orderedAscending
            }
            return lhs.id < rhs.id
        }

        return (sorted, prunedCache)
    }

    nonisolated private static func resolveSpaceLabel(spaceIDs: [UInt64], meta: SpaceMetadata?) -> String {
        guard let meta else { return "Other Space" }
        if let firstOffSpace = spaceIDs.first(where: { !meta.activeSpaceIDs.contains($0) }),
           let label = meta.labelBySpaceID[firstOffSpace] {
            return label
        }
        return "Other Space"
    }

    nonisolated private static func loadCGWindowEntries() -> [CGWindowEntry] {
        let options: CGWindowListOption = [.optionAll, .excludeDesktopElements]
        guard let rawList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return []
        }

        var entries: [CGWindowEntry] = []
        entries.reserveCapacity(rawList.count)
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
            let layer = (info[kCGWindowLayer as String] as? NSNumber)?.intValue ?? 0
            let alpha = (info[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1.0
            entries.append(
                CGWindowEntry(
                    windowID: wid,
                    pid: pid,
                    title: title,
                    bounds: bounds,
                    layer: layer,
                    alpha: alpha
                )
            )
        }
        return entries
    }

    nonisolated private static func loadOnScreenWindowIDs() -> Set<CGWindowID> {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let rawList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return []
        }
        var ids: Set<CGWindowID> = []
        for info in rawList {
            if let widNumber = info[kCGWindowNumber as String] as? NSNumber {
                ids.insert(CGWindowID(widNumber.uint32Value))
            }
        }
        return ids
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
