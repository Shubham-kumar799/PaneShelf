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
    let pid: pid_t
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
    private var remoteTokenRetryAfter: [CGWindowID: Date] = [:]
    private var scTitleCache: [CGWindowID: String] = [:]
    private var lastSCTitleFetch: Date = .distantPast
    private var wakeRefreshTask: Task<Void, Never>?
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
        wakeRefreshTask?.cancel()
        wakeRefreshTask = nil
        let center = NSWorkspace.shared.notificationCenter
        for observer in workspaceObservers {
            center.removeObserver(observer)
        }
        workspaceObservers.removeAll()
    }

    func handleSystemWake() {
        remoteTokenRetryAfter.removeAll()
        wakeRefreshTask?.cancel()
        refresh()
        wakeRefreshTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard !Task.isCancelled else { return }
            self?.refresh()
        }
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
        return NSWorkspace.shared.icon(for: .applicationBundle)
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
        let retrySnapshot = remoteTokenRetryAfter
        let scTitlesSnapshot = scTitleCache

        scanQueue.async { [weak self] in
            let (scanned, updatedCache, updatedRetry) = Self.scanWindows(
                targets: targets,
                cache: cacheSnapshot,
                retryAfter: retrySnapshot,
                scTitles: scTitlesSnapshot
            )
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.isScanning = false
                    self.windowCache = updatedCache
                    self.remoteTokenRetryAfter = updatedRetry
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
            NSWorkspace.activeSpaceDidChangeNotification,
            NSWorkspace.didWakeNotification,
            NSWorkspace.screensDidWakeNotification,
            NSWorkspace.sessionDidBecomeActiveNotification
        ]

        for name in names {
            let observer = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let activatedPID = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier
                Task { @MainActor in
                    guard let self else { return }
                    if name == NSWorkspace.didWakeNotification ||
                        name == NSWorkspace.screensDidWakeNotification ||
                        name == NSWorkspace.sessionDidBecomeActiveNotification {
                        self.handleSystemWake()
                        return
                    }
                    if name == NSWorkspace.activeSpaceDidChangeNotification {
                        self.remoteTokenRetryAfter.removeAll()
                    } else if name == NSWorkspace.didActivateApplicationNotification, let activatedPID {
                        let pidWindowIDs = self.windowCache.compactMap { entry in
                            entry.value.pid == activatedPID ? entry.key : nil
                        }
                        for wid in pidWindowIDs {
                            self.remoteTokenRetryAfter.removeValue(forKey: wid)
                        }
                    }
                    self.refresh()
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

    nonisolated private static func publishedAXWindows(for appElement: AXUIElement) -> (windows: [AXUIElement], focused: AXUIElement?) {
        var result: [AXUIElement] = []
        let primary = AccessibilityBridge.copyElementsAttribute(appElement, kAXWindowsAttribute)
        let focused = AccessibilityBridge.copyElementAttribute(appElement, kAXFocusedWindowAttribute)
        let main = AccessibilityBridge.copyElementAttribute(appElement, kAXMainWindowAttribute)

        func appendUnique(_ element: AXUIElement) {
            if !result.contains(where: { CFEqual($0, element) }) {
                result.append(element)
            }
        }

        for element in primary {
            appendUnique(element)
        }
        if let focused {
            appendUnique(focused)
        }
        if let main {
            appendUnique(main)
        }
        return (result, focused)
    }

    nonisolated private static func scanWindows(
        targets: [AppScanTarget],
        cache: [CGWindowID: CachedWindowInfo],
        retryAfter: [CGWindowID: Date],
        scTitles: [CGWindowID: String]
    ) -> ([LiveWindow], [CGWindowID: CachedWindowInfo], [CGWindowID: Date]) {
        let now = Date()
        let spaceMeta = SkyLightBridge.loadSpaceMetadata()
        let onScreenWindowIDs = loadOnScreenWindowIDs()
        let hasManagedQuery = SkyLightBridge.hasManagedWindowQuerySupport && !(spaceMeta?.allSpaceIDs.isEmpty ?? true)
        let slsRecords = hasManagedQuery
            ? SkyLightBridge.copyManagedSpaceWindows(spaceIDs: spaceMeta?.allSpaceIDs ?? [])
            : []
        let slsByPID = Dictionary(grouping: slsRecords, by: \.pid)
        let slsByWID = Dictionary(slsRecords.map { ($0.windowID, $0) }, uniquingKeysWith: { first, _ in first })

        let allCGEntries = hasManagedQuery ? [] : loadCGWindowEntries()
        let cgEntriesByPID = Dictionary(grouping: allCGEntries, by: \.pid)
        let targetsByPID = Dictionary(uniqueKeysWithValues: targets.map { ($0.pid, $0) })

        var collected: [LiveWindow] = []
        var nextCache: [CGWindowID: CachedWindowInfo] = [:]
        var nextRetry = retryAfter
        var validIDs: Set<CGWindowID> = Set(slsRecords.map(\.windowID))

        for target in targets {
            let appElement = AXUIElementCreateApplication(target.pid)
            AXUIElementSetMessagingTimeout(appElement, 0.3)

            let published = publishedAXWindows(for: appElement)
            let focusedWindow = target.isFrontmost ? published.focused : nil
            let appSLSRecords = slsByPID[target.pid] ?? []
            let cgCandidates = cgEntriesByPID[target.pid] ?? []

            var candidates: [(element: AXUIElement, wid: CGWindowID?)] = []
            var seenWIDs: Set<CGWindowID> = []
            var seenElements: [AXUIElement] = []

            for axWindow in published.windows {
                guard !seenElements.contains(where: { CFEqual($0, axWindow) }) else { continue }
                seenElements.append(axWindow)
                var wid = AccessibilityBridge.windowID(for: axWindow)
                if wid == nil && !cgCandidates.isEmpty {
                    let rawTitle = AccessibilityBridge.copyStringAttribute(axWindow, kAXTitleAttribute) ?? ""
                    let pos = AccessibilityBridge.copyPointAttribute(axWindow, kAXPositionAttribute) ?? .zero
                    let size = AccessibilityBridge.copySizeAttribute(axWindow, kAXSizeAttribute) ?? .zero
                    let rect = ScreenRect(
                        x: Double(pos.x),
                        y: Double(pos.y),
                        width: Double(size.width),
                        height: Double(size.height)
                    )
                    wid = fallbackCGWindowID(title: rawTitle, rect: rect, candidates: cgCandidates)
                }
                if let wid {
                    guard seenWIDs.insert(wid).inserted else { continue }
                }
                candidates.append((axWindow, wid))
            }

            // Probe cached AX handles for SLS-known windows not returned by published AX attributes.
            var unresolvedForRemote: Set<CGWindowID> = []
            for record in appSLSRecords where !seenWIDs.contains(record.windowID) {
                let wid = record.windowID
                if let cached = cache[wid], cached.pid == target.pid, let cachedAX = cached.axElement {
                    AXUIElementSetMessagingTimeout(cachedAX, 0.2)
                    var roleRef: CFTypeRef?
                    let roleErr = AXUIElementCopyAttributeValue(cachedAX, kAXRoleAttribute as CFString, &roleRef)
                    if roleErr == .success, (roleRef as? String) == kAXWindowRole {
                        seenWIDs.insert(wid)
                        candidates.append((cachedAX, wid))
                        continue
                    }
                }

                let wSpaces = SkyLightBridge.spaceIDs(for: wid) ?? []
                let onActiveSpace = spaceMeta.map { meta in
                    wSpaces.contains(where: { meta.activeSpaceIDs.contains($0) })
                } ?? false
                let cooldownActive = (nextRetry[wid] ?? .distantPast) > now
                if !onActiveSpace && !onScreenWindowIDs.contains(wid) && !cooldownActive {
                    unresolvedForRemote.insert(wid)
                }
            }

            if !unresolvedForRemote.isEmpty && SkyLightBridge.hasRemoteAXSupport {
                let resolved = SkyLightBridge.resolveRemoteAXWindows(
                    pid: target.pid,
                    wantedWindowIDs: unresolvedForRemote,
                    budgetMs: 220
                )
                for wid in unresolvedForRemote {
                    if let remoteAX = resolved[wid] {
                        seenWIDs.insert(wid)
                        nextRetry.removeValue(forKey: wid)
                        candidates.append((remoteAX, wid))
                    } else {
                        nextRetry[wid] = now.addingTimeInterval(15.0)
                    }
                }
            }

            // 1. Build AX-verified windows
            var axVerifiedCountForApp = 0
            var emittedWIDs: Set<CGWindowID> = []

            for (index, item) in candidates.enumerated() {
                let axWindow = item.element
                let wid = item.wid
                AXUIElementSetMessagingTimeout(axWindow, 0.25)

                let role = AccessibilityBridge.copyStringAttribute(axWindow, kAXRoleAttribute)
                guard role == kAXWindowRole else { continue }

                let subrole = AccessibilityBridge.copyStringAttribute(axWindow, kAXSubroleAttribute)
                guard subrole == kAXStandardWindowSubrole else { continue }

                if AccessibilityBridge.copyBoolAttribute(axWindow, kAXMinimizedAttribute) == true {
                    continue
                }

                let position = AccessibilityBridge.copyPointAttribute(axWindow, kAXPositionAttribute)
                    ?? wid.flatMap { slsByWID[$0]?.bounds.origin }
                    ?? .zero
                let size = AccessibilityBridge.copySizeAttribute(axWindow, kAXSizeAttribute)
                    ?? wid.flatMap { slsByWID[$0]?.bounds.size }
                    ?? .zero

                guard size.width >= 100 && size.height >= 100 else { continue }

                let axTitle = (AccessibilityBridge.copyStringAttribute(axWindow, kAXTitleAttribute) ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let slsTitle = wid.flatMap { slsByWID[$0]?.title } ?? ""
                let scTitle = wid.flatMap { scTitles[$0] } ?? ""
                let cachedTitle = wid.flatMap { cache[$0]?.title } ?? ""

                let resolvedTitle: String
                if !axTitle.isEmpty {
                    resolvedTitle = axTitle
                } else if !slsTitle.isEmpty {
                    resolvedTitle = slsTitle
                } else if !scTitle.isEmpty {
                    resolvedTitle = scTitle
                } else if !cachedTitle.isEmpty {
                    resolvedTitle = cachedTitle
                } else {
                    resolvedTitle = ""
                }

                let rawDocument = AccessibilityBridge.copyStringAttribute(axWindow, kAXDocumentAttribute)
                let documentPath = normalizeDocumentPath(rawDocument) ?? wid.flatMap { cache[$0]?.documentPath }

                let rect = ScreenRect(
                    x: Double(position.x),
                    y: Double(position.y),
                    width: Double(size.width),
                    height: Double(size.height)
                )

                var isOnCurrentSpace = true
                var resolvedSpaceID: UInt64? = spaceMeta?.activeSpaceIDs.first
                var spaceLabel: String? = nil

                if let wid {
                    validIDs.insert(wid)
                    emittedWIDs.insert(wid)
                    nextCache[wid] = CachedWindowInfo(
                        pid: target.pid,
                        title: resolvedTitle,
                        documentPath: documentPath,
                        hasKnownTitle: !resolvedTitle.isEmpty,
                        axElement: axWindow
                    )

                    if let meta = spaceMeta,
                       let wSpaces = SkyLightBridge.spaceIDs(for: wid), !wSpaces.isEmpty {
                        if let activeMatch = wSpaces.first(where: { meta.activeSpaceIDs.contains($0) }) {
                            isOnCurrentSpace = true
                            resolvedSpaceID = activeMatch
                        } else {
                            isOnCurrentSpace = false
                            resolvedSpaceID = wSpaces.first
                            spaceLabel = resolveSpaceLabel(spaceIDs: wSpaces, meta: meta)
                        }
                    }
                }

                let isFocused: Bool
                if isOnCurrentSpace, let focusedWindow {
                    isFocused = CFEqual(axWindow, focusedWindow)
                } else {
                    isFocused = false
                }

                let stableID: String
                if let wid {
                    stableID = "\(target.pid)-\(wid)"
                } else {
                    let norm = WindowSignature.normalizeTitle(resolvedTitle).lowercased()
                    stableID = "\(target.pid)-idx-\(index)-\(norm)"
                }

                let signature = WindowSignature(
                    bundleIdentifier: target.bundleIdentifier,
                    title: resolvedTitle.isEmpty ? target.appName : resolvedTitle,
                    documentPath: documentPath
                )

                axVerifiedCountForApp += 1
                collected.append(
                    LiveWindow(
                        id: stableID,
                        pid: target.pid,
                        cgWindowID: wid,
                        appName: target.appName,
                        bundleIdentifier: target.bundleIdentifier,
                        title: resolvedTitle,
                        documentPath: documentPath,
                        frame: rect,
                        isAppHidden: target.isHidden,
                        isFocused: isFocused,
                        isOnCurrentSpace: isOnCurrentSpace,
                        spaceID: resolvedSpaceID,
                        spaceLabel: spaceLabel,
                        hasKnownTitle: !resolvedTitle.isEmpty,
                        signature: signature,
                        axElement: axWindow
                    )
                )
            }

            // 2. Fallback for SLS-managed off-Space windows whose AX handle is not yet resolvable
            for record in appSLSRecords where !emittedWIDs.contains(record.windowID) && !seenWIDs.contains(record.windowID) {
                let wid = record.windowID
                if onScreenWindowIDs.contains(wid) {
                    continue
                }
                let wSpaces = SkyLightBridge.spaceIDs(for: wid) ?? []
                if let meta = spaceMeta, !wSpaces.isEmpty,
                   wSpaces.contains(where: { meta.activeSpaceIDs.contains($0) }) {
                    continue
                }

                let cached = cache[wid]
                let scTitle = (scTitles[wid] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let resolvedTitle: String
                if !record.title.isEmpty {
                    resolvedTitle = record.title
                } else if !scTitle.isEmpty {
                    resolvedTitle = scTitle
                } else if let cached, cached.hasKnownTitle, !cached.title.isEmpty {
                    resolvedTitle = cached.title
                } else {
                    resolvedTitle = ""
                }

                if target.bundleIdentifier == "com.apple.finder" && resolvedTitle.isEmpty {
                    continue
                }
                // Guard against Safari tab-group / fullscreen ghost backing windows without AX backing.
                if target.bundleIdentifier == "com.apple.Safari" && resolvedTitle.isEmpty && axVerifiedCountForApp > 0 {
                    continue
                }

                let hasKnownTitle = !resolvedTitle.isEmpty
                let documentPath = cached?.documentPath
                let spaceLabel = resolveSpaceLabel(spaceIDs: wSpaces, meta: spaceMeta)
                let offSpaceID = wSpaces.first(where: { !(spaceMeta?.activeSpaceIDs.contains($0) ?? false) }) ?? wSpaces.first

                nextCache[wid] = CachedWindowInfo(
                    pid: target.pid,
                    title: resolvedTitle,
                    documentPath: documentPath,
                    hasKnownTitle: hasKnownTitle,
                    axElement: nil
                )

                let rect = ScreenRect(
                    x: Double(record.bounds.origin.x),
                    y: Double(record.bounds.origin.y),
                    width: Double(record.bounds.size.width),
                    height: Double(record.bounds.size.height)
                )

                let signature = WindowSignature(
                    bundleIdentifier: target.bundleIdentifier,
                    title: hasKnownTitle ? resolvedTitle : target.appName,
                    documentPath: documentPath
                )

                collected.append(
                    LiveWindow(
                        id: "\(target.pid)-\(wid)",
                        pid: target.pid,
                        cgWindowID: wid,
                        appName: target.appName,
                        bundleIdentifier: target.bundleIdentifier,
                        title: resolvedTitle,
                        documentPath: documentPath,
                        frame: rect,
                        isAppHidden: target.isHidden,
                        isFocused: false,
                        isOnCurrentSpace: false,
                        spaceID: offSpaceID,
                        spaceLabel: spaceLabel,
                        hasKnownTitle: hasKnownTitle,
                        signature: signature,
                        axElement: nil
                    )
                )
            }
        }

        // 3. Degraded CGWindowList fallback only when SkyLight managed window query symbols are unavailable.
        if !hasManagedQuery {
            var seenInCollected = Set(collected.compactMap(\.cgWindowID))
            for entry in allCGEntries {
                validIDs.insert(entry.windowID)
                guard !seenInCollected.contains(entry.windowID),
                      let target = targetsByPID[entry.pid],
                      entry.layer == 0,
                      entry.alpha > 0.01,
                      entry.bounds.width >= 120,
                      entry.bounds.height >= 100 else {
                    continue
                }
                if onScreenWindowIDs.contains(entry.windowID) {
                    continue
                }
                let wSpaces = SkyLightBridge.hasSpaceQuerySupport ? (SkyLightBridge.spaceIDs(for: entry.windowID) ?? []) : []
                if SkyLightBridge.hasSpaceQuerySupport {
                    if wSpaces.isEmpty { continue }
                    if let meta = spaceMeta, wSpaces.contains(where: { meta.activeSpaceIDs.contains($0) }) {
                        continue
                    }
                }
                let entryTitle = entry.title.trimmingCharacters(in: .whitespacesAndNewlines)
                let scTitle = (scTitles[entry.windowID] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let cached = cache[entry.windowID]
                let resolvedTitle = !entryTitle.isEmpty
                    ? entryTitle
                    : (!scTitle.isEmpty ? scTitle : (cached?.title ?? ""))
                if target.bundleIdentifier == "com.apple.finder" && resolvedTitle.isEmpty {
                    continue
                }
                if target.bundleIdentifier == "com.apple.Safari" && resolvedTitle.isEmpty {
                    continue
                }
                seenInCollected.insert(entry.windowID)
                let hasKnownTitle = !resolvedTitle.isEmpty
                let spaceLabel = resolveSpaceLabel(spaceIDs: wSpaces, meta: spaceMeta)
                let offSpaceID = wSpaces.first(where: { !(spaceMeta?.activeSpaceIDs.contains($0) ?? false) }) ?? wSpaces.first
                nextCache[entry.windowID] = CachedWindowInfo(
                    pid: target.pid,
                    title: resolvedTitle,
                    documentPath: cached?.documentPath,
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
                    documentPath: cached?.documentPath
                )
                collected.append(
                    LiveWindow(
                        id: "\(target.pid)-\(entry.windowID)",
                        pid: target.pid,
                        cgWindowID: entry.windowID,
                        appName: target.appName,
                        bundleIdentifier: target.bundleIdentifier,
                        title: resolvedTitle,
                        documentPath: cached?.documentPath,
                        frame: rect,
                        isAppHidden: target.isHidden,
                        isFocused: false,
                        isOnCurrentSpace: false,
                        spaceID: offSpaceID,
                        spaceLabel: spaceLabel,
                        hasKnownTitle: hasKnownTitle,
                        signature: signature,
                        axElement: cached?.axElement
                    )
                )
            }
        }

        // 4. Prune closed windows from cache and remote-token cooldown map
        let prunedCache = nextCache.filter { validIDs.contains($0.key) }
        let prunedRetry = nextRetry.filter { validIDs.contains($0.key) && $0.value > now }

        // 5. Deterministic sorting prevents rows jumping when switching focus between windows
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

        return (sorted, prunedCache, prunedRetry)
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
