import ApplicationServices
import CoreGraphics
import Darwin
import Foundation

struct SLSWindowRecord: Sendable {
    let windowID: CGWindowID
    let pid: pid_t
    let parentID: CGWindowID
    let level: Int32
    let tags: UInt64
    let attributes: UInt64
    let alpha: Float
    let bounds: CGRect
    let title: String
    let isMinimized: Bool
}

struct SpaceMetadata: Sendable {
    let allSpaceIDs: [UInt64]
    let activeSpaceIDs: Set<UInt64>
    let fullscreenSpaceIDs: Set<UInt64>
    let labelBySpaceID: [UInt64: String]
}

enum SkyLightBridge {
    private typealias GetProcessForPIDFn = @convention(c) (
        pid_t,
        UnsafeMutableRawPointer
    ) -> OSStatus

    private typealias SetFrontProcessWithOptionsFn = @convention(c) (
        UnsafeMutableRawPointer,
        UInt32,
        UInt32
    ) -> CGError

    private typealias PostEventRecordToFn = @convention(c) (
        UnsafeMutableRawPointer,
        UnsafeMutablePointer<UInt8>
    ) -> CGError

    private typealias SpaceSetFrontPSNFn = @convention(c) (
        Int32,
        UInt64,
        ProcessSerialNumber
    ) -> CGError

    private typealias MainConnectionIDFn = @convention(c) () -> Int32
    private typealias CopyManagedDisplaySpacesFn = @convention(c) (Int32) -> Unmanaged<CFArray>?
    private typealias CopySpacesForWindowsFn = @convention(c) (Int32, Int32, CFArray) -> Unmanaged<CFArray>?
    private typealias GetActiveSpaceFn = @convention(c) (Int32) -> UInt64

    private typealias CopyWindowsWithOptionsAndTagsFn = @convention(c) (
        Int32,
        UInt32,
        CFArray,
        UInt32,
        UnsafeMutablePointer<UInt64>,
        UnsafeMutablePointer<UInt64>
    ) -> Unmanaged<CFArray>?

    private typealias WindowQueryWindowsFn = @convention(c) (
        Int32,
        CFArray,
        Int32
    ) -> Unmanaged<CFTypeRef>?

    private typealias WindowQueryResultCopyWindowsFn = @convention(c) (CFTypeRef) -> Unmanaged<CFTypeRef>?
    private typealias WindowIteratorAdvanceFn = @convention(c) (CFTypeRef) -> Bool
    private typealias WindowIteratorGetUInt32Fn = @convention(c) (CFTypeRef) -> UInt32
    private typealias WindowIteratorGetInt32Fn = @convention(c) (CFTypeRef) -> Int32
    private typealias WindowIteratorGetUInt64Fn = @convention(c) (CFTypeRef) -> UInt64
    private typealias WindowIteratorGetFloatFn = @convention(c) (CFTypeRef) -> Float
    private typealias WindowIteratorCopyStringFn = @convention(c) (CFTypeRef) -> Unmanaged<CFString>?

    private typealias GetWindowOwnerFn = @convention(c) (Int32, CGWindowID, UnsafeMutablePointer<Int32>) -> CGError
    private typealias ConnectionGetPIDFn = @convention(c) (Int32, UnsafeMutablePointer<pid_t>) -> CGError
    private typealias GetWindowBoundsFn = @convention(c) (Int32, CGWindowID, UnsafeMutablePointer<CGRect>) -> CGError
    private typealias CopyWindowPropertyFn = @convention(c) (
        Int32,
        CGWindowID,
        CFString,
        UnsafeMutablePointer<Unmanaged<CFTypeRef>?>
    ) -> CGError

    private typealias AXUIElementCreateWithRemoteTokenFn = @convention(c) (CFData) -> Unmanaged<AXUIElement>?
    private typealias AXUIElementGetWindowFn = @convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError
    private typealias HWCaptureWindowListFn = @convention(c) (
        Int32,
        UnsafeMutablePointer<CGWindowID>,
        Int32,
        UInt32
    ) -> Unmanaged<CFArray>?

    private final class Symbols: @unchecked Sendable {
        static let shared = Symbols()

        let getProcessForPID: GetProcessForPIDFn?
        let setFrontProcessWithOptions: SetFrontProcessWithOptionsFn?
        let postEventRecordTo: PostEventRecordToFn?
        let spaceSetFrontPSN: SpaceSetFrontPSNFn?

        let mainConnectionID: MainConnectionIDFn?
        let copyManagedDisplaySpaces: CopyManagedDisplaySpacesFn?
        let copySpacesForWindows: CopySpacesForWindowsFn?
        let getActiveSpace: GetActiveSpaceFn?

        let copyWindowsWithOptionsAndTags: CopyWindowsWithOptionsAndTagsFn?
        let windowQueryWindows: WindowQueryWindowsFn?
        let windowQueryResultCopyWindows: WindowQueryResultCopyWindowsFn?
        let windowIteratorAdvance: WindowIteratorAdvanceFn?
        let windowIteratorGetWindowID: WindowIteratorGetUInt32Fn?
        let windowIteratorGetParentID: WindowIteratorGetUInt32Fn?
        let windowIteratorGetLevel: WindowIteratorGetInt32Fn?
        let windowIteratorGetTags: WindowIteratorGetUInt64Fn?
        let windowIteratorGetAttributes: WindowIteratorGetUInt64Fn?
        let windowIteratorGetPID: WindowIteratorGetInt32Fn?
        let windowIteratorGetAlpha: WindowIteratorGetFloatFn?
        let windowIteratorCopyTitle: WindowIteratorCopyStringFn?

        let getWindowOwner: GetWindowOwnerFn?
        let connectionGetPID: ConnectionGetPIDFn?
        let getWindowBounds: GetWindowBoundsFn?
        let copyWindowProperty: CopyWindowPropertyFn?

        let axCreateWithRemoteToken: AXUIElementCreateWithRemoteTokenFn?
        let axGetWindow: AXUIElementGetWindowFn?
        let hwCaptureWindowList: HWCaptureWindowListFn?

        private let skyLightHandle: UnsafeMutableRawPointer?
        private let appServicesHandle: UnsafeMutableRawPointer?

        private init() {
            let skyLight = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
            let appServices = dlopen(
                "/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices",
                RTLD_LAZY
            )
            self.skyLightHandle = skyLight
            self.appServicesHandle = appServices

            let rtldDefault = UnsafeMutableRawPointer(bitPattern: -2)
            func load<T>(_ handle: UnsafeMutableRawPointer?, _ names: [String], as type: T.Type) -> T? {
                for name in names {
                    if let handle, let sym = dlsym(handle, name) {
                        return unsafeBitCast(sym, to: T.self)
                    }
                    if let rtldDefault, let sym = dlsym(rtldDefault, name) {
                        return unsafeBitCast(sym, to: T.self)
                    }
                }
                return nil
            }

            self.getProcessForPID = load(appServices, ["GetProcessForPID"], as: GetProcessForPIDFn.self)
            self.setFrontProcessWithOptions = load(
                skyLight,
                ["_SLPSSetFrontProcessWithOptions"],
                as: SetFrontProcessWithOptionsFn.self
            )
            self.postEventRecordTo = load(skyLight, ["SLPSPostEventRecordTo"], as: PostEventRecordToFn.self)
            self.spaceSetFrontPSN = load(skyLight, ["SLSSpaceSetFrontPSN", "CGSSpaceSetFrontPSN"], as: SpaceSetFrontPSNFn.self)

            self.mainConnectionID = load(skyLight, ["SLSMainConnectionID", "CGSMainConnectionID"], as: MainConnectionIDFn.self)
            self.copyManagedDisplaySpaces = load(
                skyLight,
                ["SLSCopyManagedDisplaySpaces", "CGSCopyManagedDisplaySpaces"],
                as: CopyManagedDisplaySpacesFn.self
            )
            self.copySpacesForWindows = load(
                skyLight,
                ["SLSCopySpacesForWindows", "CGSCopySpacesForWindows"],
                as: CopySpacesForWindowsFn.self
            )
            self.getActiveSpace = load(skyLight, ["SLSGetActiveSpace", "CGSGetActiveSpace"], as: GetActiveSpaceFn.self)

            self.copyWindowsWithOptionsAndTags = load(
                skyLight,
                ["SLSCopyWindowsWithOptionsAndTags", "CGSCopyWindowsWithOptionsAndTags"],
                as: CopyWindowsWithOptionsAndTagsFn.self
            )
            self.windowQueryWindows = load(skyLight, ["SLSWindowQueryWindows"], as: WindowQueryWindowsFn.self)
            self.windowQueryResultCopyWindows = load(
                skyLight,
                ["SLSWindowQueryResultCopyWindows"],
                as: WindowQueryResultCopyWindowsFn.self
            )
            self.windowIteratorAdvance = load(skyLight, ["SLSWindowIteratorAdvance"], as: WindowIteratorAdvanceFn.self)
            self.windowIteratorGetWindowID = load(
                skyLight,
                ["SLSWindowIteratorGetWindowID"],
                as: WindowIteratorGetUInt32Fn.self
            )
            self.windowIteratorGetParentID = load(
                skyLight,
                ["SLSWindowIteratorGetParentID"],
                as: WindowIteratorGetUInt32Fn.self
            )
            self.windowIteratorGetLevel = load(
                skyLight,
                ["SLSWindowIteratorGetLevel"],
                as: WindowIteratorGetInt32Fn.self
            )
            self.windowIteratorGetTags = load(
                skyLight,
                ["SLSWindowIteratorGetTags"],
                as: WindowIteratorGetUInt64Fn.self
            )
            self.windowIteratorGetAttributes = load(
                skyLight,
                ["SLSWindowIteratorGetAttributes"],
                as: WindowIteratorGetUInt64Fn.self
            )
            self.windowIteratorGetPID = load(
                skyLight,
                ["SLSWindowIteratorGetPID"],
                as: WindowIteratorGetInt32Fn.self
            )
            self.windowIteratorGetAlpha = load(
                skyLight,
                ["SLSWindowIteratorGetAlpha"],
                as: WindowIteratorGetFloatFn.self
            )
            self.windowIteratorCopyTitle = load(
                skyLight,
                ["SLSWindowIteratorCopyTitle"],
                as: WindowIteratorCopyStringFn.self
            )

            self.getWindowOwner = load(skyLight, ["SLSGetWindowOwner", "CGSGetWindowOwner"], as: GetWindowOwnerFn.self)
            self.connectionGetPID = load(skyLight, ["SLSConnectionGetPID", "CGSConnectionGetPID"], as: ConnectionGetPIDFn.self)
            self.getWindowBounds = load(skyLight, ["SLSGetWindowBounds", "CGSGetWindowBounds"], as: GetWindowBoundsFn.self)
            self.copyWindowProperty = load(
                skyLight,
                ["SLSCopyWindowProperty", "CGSCopyWindowProperty"],
                as: CopyWindowPropertyFn.self
            )
            self.hwCaptureWindowList = load(
                skyLight,
                ["SLSHWCaptureWindowList", "CGSHWCaptureWindowList"],
                as: HWCaptureWindowListFn.self
            )

            self.axCreateWithRemoteToken = load(
                appServices,
                ["_AXUIElementCreateWithRemoteToken"],
                as: AXUIElementCreateWithRemoteTokenFn.self
            )
            self.axGetWindow = load(appServices, ["_AXUIElementGetWindow"], as: AXUIElementGetWindowFn.self)
        }
    }

    nonisolated static var hasSpaceQuerySupport: Bool {
        let syms = Symbols.shared
        return syms.mainConnectionID != nil && syms.copySpacesForWindows != nil
    }

    nonisolated static var hasManagedWindowQuerySupport: Bool {
        let syms = Symbols.shared
        return syms.mainConnectionID != nil &&
            syms.copyWindowsWithOptionsAndTags != nil &&
            syms.windowQueryWindows != nil &&
            syms.windowQueryResultCopyWindows != nil &&
            syms.windowIteratorAdvance != nil &&
            syms.windowIteratorGetWindowID != nil &&
            syms.windowIteratorGetParentID != nil &&
            syms.windowIteratorGetLevel != nil &&
            syms.windowIteratorGetTags != nil &&
            syms.windowIteratorGetAttributes != nil
    }

    nonisolated static var hasRemoteAXSupport: Bool {
        let syms = Symbols.shared
        return syms.axCreateWithRemoteToken != nil && syms.axGetWindow != nil
    }

    private nonisolated static func extractSpaceID(_ dict: [String: Any]) -> UInt64? {
        if let n = dict["ManagedSpaceID"] as? NSNumber {
            return n.uint64Value
        }
        if let n = dict["id64"] as? NSNumber {
            return n.uint64Value
        }
        return nil
    }

    nonisolated static func loadSpaceMetadata() -> SpaceMetadata? {
        let syms = Symbols.shared
        guard let mainConnectionID = syms.mainConnectionID,
              let copyManagedDisplaySpaces = syms.copyManagedDisplaySpaces else {
            return nil
        }

        let conn = mainConnectionID()
        guard let rawDisplays = copyManagedDisplaySpaces(conn)?.takeRetainedValue() as? [[String: Any]] else {
            return nil
        }

        var allSpaceIDs: [UInt64] = []
        var activeSpaceIDs: Set<UInt64> = []
        var fullscreenSpaceIDs: Set<UInt64> = []
        var labelBySpaceID: [UInt64: String] = [:]
        var seenSpaceIDs: Set<UInt64> = []
        var desktopIndex = 1
        var otherIndex = 1

        for display in rawDisplays {
            if let currentSpace = display["Current Space"] as? [String: Any],
               let currentID = extractSpaceID(currentSpace) {
                activeSpaceIDs.insert(currentID)
            }

            guard let spaces = display["Spaces"] as? [[String: Any]] else { continue }
            for space in spaces {
                guard let spaceID = extractSpaceID(space) else { continue }
                if seenSpaceIDs.insert(spaceID).inserted {
                    allSpaceIDs.append(spaceID)
                }

                let type = (space["type"] as? NSNumber)?.intValue ?? 0
                if type == 0 {
                    labelBySpaceID[spaceID] = "Desktop \(desktopIndex)"
                    desktopIndex += 1
                } else if type == 4 {
                    fullscreenSpaceIDs.insert(spaceID)
                    labelBySpaceID[spaceID] = "Full Screen"
                } else {
                    labelBySpaceID[spaceID] = "Space \(otherIndex)"
                    otherIndex += 1
                }
            }
        }

        return SpaceMetadata(
            allSpaceIDs: allSpaceIDs,
            activeSpaceIDs: activeSpaceIDs,
            fullscreenSpaceIDs: fullscreenSpaceIDs,
            labelBySpaceID: labelBySpaceID
        )
    }

    nonisolated static func activeSpaceID() -> UInt64? {
        let syms = Symbols.shared
        guard let mainConnectionID = syms.mainConnectionID,
              let getActiveSpace = syms.getActiveSpace else {
            return loadSpaceMetadata()?.activeSpaceIDs.first
        }
        let sid = getActiveSpace(mainConnectionID())
        return sid == 0 ? loadSpaceMetadata()?.activeSpaceIDs.first : sid
    }

    nonisolated static func activeSpaceIDs() -> Set<UInt64> {
        var ids = loadSpaceMetadata()?.activeSpaceIDs ?? []
        if let active = activeSpaceID() {
            ids.insert(active)
        }
        return ids
    }

    nonisolated static func spaceIDs(for windowID: CGWindowID) -> [UInt64]? {
        let syms = Symbols.shared
        guard let mainConnectionID = syms.mainConnectionID,
              let copySpacesForWindows = syms.copySpacesForWindows else {
            return nil
        }

        let conn = mainConnectionID()
        let windowArray = [NSNumber(value: windowID)] as CFArray
        // 0x7 = kCGSAllSpacesMask (current + other + fullscreen spaces)
        guard let numbers = copySpacesForWindows(conn, 0x7, windowArray)?.takeRetainedValue() as? [NSNumber] else {
            return []
        }
        return numbers.map(\.uint64Value)
    }

    /// Enumerates real managed windows across all Spaces (current, desktop, and full-screen),
    /// excluding minimized windows, child/sheet surfaces, and Safari/Electron auxiliary backing windows.
    nonisolated static func copyManagedSpaceWindows(spaceIDs: [UInt64]) -> [SLSWindowRecord] {
        let syms = Symbols.shared
        guard !spaceIDs.isEmpty,
              let mainConnectionID = syms.mainConnectionID,
              let copyWindows = syms.copyWindowsWithOptionsAndTags,
              let queryWindows = syms.windowQueryWindows,
              let copyResult = syms.windowQueryResultCopyWindows,
              let advance = syms.windowIteratorAdvance,
              let getWID = syms.windowIteratorGetWindowID,
              let getParent = syms.windowIteratorGetParentID,
              let getLevel = syms.windowIteratorGetLevel,
              let getTags = syms.windowIteratorGetTags,
              let getAttrs = syms.windowIteratorGetAttributes else {
            return []
        }

        let conn = mainConnectionID()
        let spacesArray = spaceIDs.map { NSNumber(value: $0) } as CFArray
        var setTags: UInt64 = 0
        var clearTags: UInt64 = 0
        // 0x2 excludes minimized and hidden/tabbed backing windows across Spaces.
        let options: UInt32 = 0x2
        guard let rawList = copyWindows(conn, 0, spacesArray, options, &setTags, &clearTags)?.takeRetainedValue(),
              CFArrayGetCount(rawList) > 0 else {
            return []
        }

        // Option bit 0 (1) requests window titles for SLSWindowIteratorCopyTitle.
        guard let query = queryWindows(conn, rawList, 1)?.takeRetainedValue(),
              let iterator = copyResult(query)?.takeRetainedValue() else {
            return []
        }

        let minimizedTagBit: UInt64 = 1 << 60
        var records: [SLSWindowRecord] = []
        var seenWIDs: Set<CGWindowID> = []
        records.reserveCapacity(CFArrayGetCount(rawList))

        while advance(iterator) {
            let wid = getWID(iterator)
            guard wid != 0, seenWIDs.insert(wid).inserted else { continue }

            let parentID = getParent(iterator)
            let level = getLevel(iterator)
            let tags = getTags(iterator)
            let attrs = getAttrs(iterator)

            guard parentID == 0, level == 0 else { continue }

            let validTagBit = ((tags & 0x1) != 0) || (((tags & 0x2) != 0) && ((tags & 0x80000000) != 0))
            let isNormalAttr = ((attrs & 0x2) != 0) || ((tags & 0x400000000000000) != 0)
            let isMinimized = (tags & minimizedTagBit) != 0

            guard validTagBit, isNormalAttr, !isMinimized else { continue }

            let alpha = syms.windowIteratorGetAlpha?(iterator) ?? 1.0
            guard alpha > 0.01 else { continue }

            var resolvedPID: pid_t = 0
            if let getPID = syms.windowIteratorGetPID {
                resolvedPID = getPID(iterator)
            }
            if resolvedPID <= 0,
               let getOwner = syms.getWindowOwner,
               let connGetPID = syms.connectionGetPID {
                var ownerCID: Int32 = 0
                if getOwner(conn, wid, &ownerCID) == .success && ownerCID != 0 {
                    var pid: pid_t = 0
                    if connGetPID(ownerCID, &pid) == .success && pid > 0 {
                        resolvedPID = pid
                    }
                }
            }
            guard resolvedPID > 0 else { continue }

            var bounds = CGRect.zero
            if let getBounds = syms.getWindowBounds {
                guard getBounds(conn, wid, &bounds) == .success else { continue }
                guard bounds.width >= 100 && bounds.height >= 100 else { continue }
            }

            var title = syms.windowIteratorCopyTitle?(iterator)?.takeRetainedValue() as String? ?? ""
            title = title.trimmingCharacters(in: .whitespacesAndNewlines)
            if title.isEmpty, let propTitle = windowPropertyTitle(conn: conn, windowID: wid) {
                title = propTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            }

            records.append(
                SLSWindowRecord(
                    windowID: wid,
                    pid: resolvedPID,
                    parentID: parentID,
                    level: level,
                    tags: tags,
                    attributes: attrs,
                    alpha: alpha,
                    bounds: bounds,
                    title: title,
                    isMinimized: isMinimized
                )
            )
        }

        return records
    }

    private nonisolated static func windowPropertyTitle(conn: Int32, windowID: CGWindowID) -> String? {
        guard let copyProperty = Symbols.shared.copyWindowProperty else { return nil }
        var value: Unmanaged<CFTypeRef>?
        let err = copyProperty(conn, windowID, "kCGSWindowTitle" as CFString, &value)
        guard err == .success, let cf = value?.takeRetainedValue() else { return nil }
        return cf as? String
    }

    /// Resolves AXUIElements for off-Space windows by scanning the target process's remote AX token IDs.
    /// Uses a single reusable 20-byte buffer and enforces a strict wall-clock budget.
    nonisolated static func resolveRemoteAXWindows(
        pid: pid_t,
        wantedWindowIDs: Set<CGWindowID>,
        budgetMs: Double = 220
    ) -> [CGWindowID: AXUIElement] {
        let syms = Symbols.shared
        guard !wantedWindowIDs.isEmpty,
              let createRemote = syms.axCreateWithRemoteToken,
              let getWindow = syms.axGetWindow else {
            return [:]
        }

        guard let tokenData = CFDataCreateMutable(kCFAllocatorDefault, 20) else { return [:] }
        CFDataSetLength(tokenData, 20)
        guard let bytes = CFDataGetMutableBytePtr(tokenData) else { return [:] }
        memset(bytes, 0, 20)

        var pidField = pid
        memcpy(bytes, &pidField, 4)
        var magic: UInt32 = 0x636f636f
        memcpy(bytes + 8, &magic, 4)

        var remaining = wantedWindowIDs
        var found: [CGWindowID: AXUIElement] = [:]
        found.reserveCapacity(wantedWindowIDs.count)

        let deadline = DispatchTime.now().uptimeNanoseconds + UInt64(max(10, budgetMs) * 1_000_000)

        for elementID in UInt64(0)..<0x7fff {
            if elementID % 64 == 0 && DispatchTime.now().uptimeNanoseconds >= deadline {
                break
            }

            var idField = elementID
            memcpy(bytes + 12, &idField, 8)

            guard let element = createRemote(tokenData)?.takeRetainedValue() else {
                continue
            }

            var wid: CGWindowID = 0
            let widErr = getWindow(element, &wid)
            guard widErr == .success, wid != 0, remaining.contains(wid) else {
                continue
            }

            AXUIElementSetMessagingTimeout(element, 0.15)
            var roleValue: CFTypeRef?
            let roleErr = AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &roleValue)
            if roleErr == .cannotComplete {
                break
            }
            guard roleErr == .success, (roleValue as? String) == kAXWindowRole else {
                continue
            }

            found[wid] = element
            remaining.remove(wid)
            if remaining.isEmpty {
                break
            }
        }

        return found
    }

    /// Focuses a specific window by CGWindowID via SkyLight, triggering macOS's native Space switch animation
    /// when the window resides on another Desktop or Full-Screen Space.
    nonisolated static func focusWindow(pid: pid_t, windowID: CGWindowID) -> Bool {
        let syms = Symbols.shared
        guard let getProcessForPID = syms.getProcessForPID,
              let setFrontProcessWithOptions = syms.setFrontProcessWithOptions,
              let postEventRecordTo = syms.postEventRecordTo else {
            return false
        }

        var psn = ProcessSerialNumber()
        let psnStatus = withUnsafeMutablePointer(to: &psn) { ptr in
            getProcessForPID(pid, UnsafeMutableRawPointer(ptr))
        }
        guard psnStatus == OSStatus(noErr) else {
            return false
        }

        let userGenerated: UInt32 = 0x200
        let frontResult = withUnsafeMutablePointer(to: &psn) { ptr in
            setFrontProcessWithOptions(UnsafeMutableRawPointer(ptr), windowID, userGenerated)
        }

        var bytes = [UInt8](repeating: 0, count: 0x100)
        bytes[0x04] = 0xf8
        bytes[0x3a] = 0x10

        let leftButtonDown = CGEventSource.buttonState(.combinedSessionState, button: .left)
        bytes[0xc4] = leftButtonDown ? 1 : 0

        // Finite off-content coordinates avoid Q_ASSERT(!qIsNaN(value)) crashes in Qt/Electron apps.
        var point = CGPoint(x: 300_000, y: 300_000)
        withUnsafeBytes(of: &point) { raw in
            for i in 0..<raw.count {
                bytes[0x10 + i] = raw[i]
                bytes[0x20 + i] = raw[i]
            }
        }

        var wid = windowID
        withUnsafeBytes(of: &wid) { raw in
            for i in 0..<raw.count {
                bytes[0x3c + i] = raw[i]
            }
        }

        withUnsafeMutablePointer(to: &psn) { psnPtr in
            let rawPSN = UnsafeMutableRawPointer(psnPtr)
            bytes.withUnsafeMutableBufferPointer { buf in
                guard let base = buf.baseAddress else { return }
                base[0x08] = 0x01
                _ = postEventRecordTo(rawPSN, base)
                base[0x08] = 0x02
                _ = postEventRecordTo(rawPSN, base)
            }
        }

        return frontResult == .success
    }

    /// Restores the front process remembered by the origin Space after a cross-Space switch.
    nonisolated static func setSpaceFrontPSN(spaceID: UInt64, pid: pid_t) {
        let syms = Symbols.shared
        guard let mainConnectionID = syms.mainConnectionID,
              let getProcessForPID = syms.getProcessForPID,
              let spaceSetFrontPSN = syms.spaceSetFrontPSN else {
            return
        }

        var psn = ProcessSerialNumber()
        let status = withUnsafeMutablePointer(to: &psn) { ptr in
            getProcessForPID(pid, UnsafeMutableRawPointer(ptr))
        }
        guard status == OSStatus(noErr) else { return }

        _ = spaceSetFrontPSN(mainConnectionID(), spaceID, psn)
    }

    /// Captures a window image via SkyLight hardware capture (works across Spaces when Screen Recording is granted).
    nonisolated static func captureWindowImage(windowID: CGWindowID) -> CGImage? {
        let syms = Symbols.shared
        guard let mainConnectionID = syms.mainConnectionID,
              let hwCaptureWindowList = syms.hwCaptureWindowList else {
            return nil
        }

        var wid = windowID
        // kCGSWindowCaptureIgnoreGlobalClipShape (1 << 11) | kCGSWindowCaptureNominalResolution (1 << 9)
        let options: UInt32 = (1 << 11) | (1 << 9)
        guard let array = hwCaptureWindowList(mainConnectionID(), &wid, 1, options)?.takeRetainedValue() else {
            return nil
        }
        guard CFArrayGetCount(array) > 0, let rawPtr = CFArrayGetValueAtIndex(array, 0) else {
            return nil
        }
        let cfObj = Unmanaged<CFTypeRef>.fromOpaque(rawPtr).takeUnretainedValue()
        guard CFGetTypeID(cfObj) == CGImage.typeID else {
            return nil
        }
        return (cfObj as! CGImage)
    }
}
