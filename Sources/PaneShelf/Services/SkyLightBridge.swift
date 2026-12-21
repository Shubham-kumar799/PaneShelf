import CoreGraphics
import Darwin
import Foundation

private struct CGSProcessSerialNumber {
    var highLongOfPSN: UInt32 = 0
    var lowLongOfPSN: UInt32 = 0
}

struct SpaceMetadata: Sendable {
    let activeSpaceIDs: Set<UInt64>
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

    private typealias MainConnectionIDFn = @convention(c) () -> Int32
    private typealias CopyManagedDisplaySpacesFn = @convention(c) (Int32) -> Unmanaged<CFArray>?
    private typealias CopySpacesForWindowsFn = @convention(c) (Int32, Int32, CFArray) -> Unmanaged<CFArray>?

    private final class Symbols: @unchecked Sendable {
        static let shared = Symbols()

        let getProcessForPID: GetProcessForPIDFn?
        let setFrontProcessWithOptions: SetFrontProcessWithOptionsFn?
        let postEventRecordTo: PostEventRecordToFn?
        let mainConnectionID: MainConnectionIDFn?
        let copyManagedDisplaySpaces: CopyManagedDisplaySpacesFn?
        let copySpacesForWindows: CopySpacesForWindowsFn?

        private let handle: UnsafeMutableRawPointer?

        private init() {
            let rtldDefault = UnsafeMutableRawPointer(bitPattern: -2)
            self.getProcessForPID = rtldDefault
                .flatMap { dlsym($0, "GetProcessForPID") }
                .map { unsafeBitCast($0, to: GetProcessForPIDFn.self) }

            let skyLight = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
            self.handle = skyLight

            self.setFrontProcessWithOptions = skyLight
                .flatMap { dlsym($0, "_SLPSSetFrontProcessWithOptions") }
                .map { unsafeBitCast($0, to: SetFrontProcessWithOptionsFn.self) }

            self.postEventRecordTo = skyLight
                .flatMap { dlsym($0, "SLPSPostEventRecordTo") }
                .map { unsafeBitCast($0, to: PostEventRecordToFn.self) }

            self.mainConnectionID = skyLight
                .flatMap { dlsym($0, "CGSMainConnectionID") }
                .map { unsafeBitCast($0, to: MainConnectionIDFn.self) }

            self.copyManagedDisplaySpaces = skyLight
                .flatMap { dlsym($0, "CGSCopyManagedDisplaySpaces") }
                .map { unsafeBitCast($0, to: CopyManagedDisplaySpacesFn.self) }

            self.copySpacesForWindows = skyLight
                .flatMap { dlsym($0, "CGSCopySpacesForWindows") }
                .map { unsafeBitCast($0, to: CopySpacesForWindowsFn.self) }
        }
    }

    nonisolated static var hasSpaceQuerySupport: Bool {
        let syms = Symbols.shared
        return syms.mainConnectionID != nil && syms.copySpacesForWindows != nil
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

        var activeSpaceIDs: Set<UInt64> = []
        var labelBySpaceID: [UInt64: String] = [:]
        var desktopIndex = 1
        var otherIndex = 1

        for display in rawDisplays {
            if let currentSpace = display["Current Space"] as? [String: Any],
               let idNumber = currentSpace["id64"] as? NSNumber {
                activeSpaceIDs.insert(idNumber.uint64Value)
            }

            guard let spaces = display["Spaces"] as? [[String: Any]] else { continue }
            for space in spaces {
                guard let idNumber = space["id64"] as? NSNumber else { continue }
                let spaceID = idNumber.uint64Value
                let type = (space["type"] as? NSNumber)?.intValue ?? 0

                if type == 0 {
                    labelBySpaceID[spaceID] = "Desktop \(desktopIndex)"
                    desktopIndex += 1
                } else if type == 4 {
                    labelBySpaceID[spaceID] = "Full Screen"
                } else {
                    labelBySpaceID[spaceID] = "Space \(otherIndex)"
                    otherIndex += 1
                }
            }
        }

        return SpaceMetadata(activeSpaceIDs: activeSpaceIDs, labelBySpaceID: labelBySpaceID)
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

    /// Focuses a specific window by CGWindowID via SkyLight, triggering macOS's native Space switch animation
    /// when the window resides on another Desktop or Full-Screen Space.
    nonisolated static func focusWindow(pid: pid_t, windowID: CGWindowID) -> Bool {
        let syms = Symbols.shared
        guard let getProcessForPID = syms.getProcessForPID,
              let setFrontProcessWithOptions = syms.setFrontProcessWithOptions,
              let postEventRecordTo = syms.postEventRecordTo else {
            return false
        }

        var psn = CGSProcessSerialNumber()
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

        var down = [UInt8](repeating: 0, count: 0x100)
        down[0x04] = 0xf8
        down[0x3a] = 0x10

        // Finite off-content coordinates avoid Q_ASSERT(!qIsNaN(value)) crashes in Qt/Electron apps.
        var point = CGPoint(x: 300_000, y: 300_000)
        withUnsafeBytes(of: &point) { raw in
            for i in 0..<raw.count {
                down[0x10 + i] = raw[i]
                down[0x20 + i] = raw[i]
            }
        }

        var wid = windowID
        withUnsafeBytes(of: &wid) { raw in
            for i in 0..<raw.count {
                down[0x3c + i] = raw[i]
            }
        }

        down[0x08] = 0x01
        var up = down
        up[0x08] = 0x02

        withUnsafeMutablePointer(to: &psn) { psnPtr in
            let rawPSN = UnsafeMutableRawPointer(psnPtr)
            down.withUnsafeMutableBufferPointer { buf in
                guard let base = buf.baseAddress else { return }
                _ = postEventRecordTo(rawPSN, base)
            }
            up.withUnsafeMutableBufferPointer { buf in
                guard let base = buf.baseAddress else { return }
                _ = postEventRecordTo(rawPSN, base)
            }
        }

        return frontResult == .success
    }
}
