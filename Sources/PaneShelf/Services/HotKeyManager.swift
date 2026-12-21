import Carbon.HIToolbox
import Foundation

enum HotKeyAction: UInt32 {
    case toggleSidebar = 1
}

final class HotKeyManager {
    private var hotKeyRefs: [EventHotKeyRef] = []
    private var eventHandlerRef: EventHandlerRef?
    private let onAction: (HotKeyAction) -> Void

    private static let signature: OSType = fourCharCode("PNSF")

    init(onAction: @escaping (HotKeyAction) -> Void) {
        self.onAction = onAction
        installHandler()
    }

    deinit {
        unregisterAll()
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
        }
    }

    func registerAll() {
        unregisterAll()
        // Option + S: toggle / focus sidebar
        register(keyCode: UInt32(kVK_ANSI_S), modifiers: UInt32(optionKey), id: .toggleSidebar)
    }

    func unregisterAll() {
        for ref in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
    }

    private func register(keyCode: UInt32, modifiers: UInt32, id: HotKeyAction) {
        let hotKeyID = EventHotKeyID(signature: Self.signature, id: id.rawValue)
        var hotKeyRef: EventHotKeyRef?
        let status = RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
        if status == OSStatus(noErr), let hotKeyRef {
            hotKeyRefs.append(hotKeyRef)
        }
    }

    private func installHandler() {
        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let callback: EventHandlerUPP = { _, event, userData -> OSStatus in
            guard let event, let userData else { return OSStatus(eventNotHandledErr) }
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            guard status == OSStatus(noErr), hotKeyID.signature == HotKeyManager.signature else {
                return OSStatus(eventNotHandledErr)
            }
            guard let action = HotKeyAction(rawValue: hotKeyID.id) else {
                return OSStatus(eventNotHandledErr)
            }

            let manager = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
            DispatchQueue.main.async {
                manager.onAction(action)
            }
            return OSStatus(noErr)
        }

        InstallEventHandler(
            GetApplicationEventTarget(),
            callback,
            1,
            &eventSpec,
            Unmanaged.passUnretained(self).toOpaque(),
            &eventHandlerRef
        )
    }

    private static func fourCharCode(_ string: String) -> OSType {
        string.utf8.reduce(0) { ($0 << 8) + OSType($1) }
    }
}
