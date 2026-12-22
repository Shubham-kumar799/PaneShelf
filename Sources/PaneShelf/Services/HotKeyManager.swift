import AppKit
import ApplicationServices
import Carbon.HIToolbox
import CoreGraphics
import Foundation

enum HotKeyAction: UInt32 {
    case toggleSidebar = 1
}

final class HotKeyManager {
    private var hotKeyRefs: [EventHotKeyRef] = []
    private var eventHandlerRef: EventHandlerRef?
    private var eventTap: CFMachPort?
    private var eventTapSource: CFRunLoopSource?
    private var globalKeyMonitor: Any?
    private var lastTriggeredTime: CFAbsoluteTime = 0
    private let onAction: (HotKeyAction) -> Void

    private static let signature: OSType = fourCharCode("PNSF")
    private static let debounceInterval: CFAbsoluteTime = 0.25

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
        // Option + S: toggle / focus sidebar (zero-permission Carbon fallback)
        register(keyCode: UInt32(kVK_ANSI_S), modifiers: UInt32(optionKey), id: .toggleSidebar)
        installEventTapIfPossible()
        if eventTap == nil {
            installGlobalKeyMonitorFallback()
        }
    }

    func refreshEventTapIfNeeded() {
        guard eventTap == nil, AXIsProcessTrusted() else { return }
        installEventTapIfPossible()
        if eventTap != nil, let globalKeyMonitor {
            NSEvent.removeMonitor(globalKeyMonitor)
            self.globalKeyMonitor = nil
        }
    }

    func handleSystemWake() {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in
                self?.handleSystemWake()
            }
            return
        }
        let trusted = AXIsProcessTrusted()
        if let tap = eventTap, CFMachPortIsValid(tap) {
            if !CGEvent.tapIsEnabled(tap: tap) && trusted {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
        }
        let tapHealthy: Bool
        if let tap = eventTap, CFMachPortIsValid(tap), CGEvent.tapIsEnabled(tap: tap) {
            tapHealthy = true
        } else {
            tapHealthy = false
        }
        if !tapHealthy && trusted {
            registerAll()
        } else if hotKeyRefs.isEmpty {
            register(keyCode: UInt32(kVK_ANSI_S), modifiers: UInt32(optionKey), id: .toggleSidebar)
        }
    }

    func dispatchAction(_ action: HotKeyAction) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in
                self?.dispatchAction(action)
            }
            return
        }
        let now = CFAbsoluteTimeGetCurrent()
        guard now - lastTriggeredTime >= Self.debounceInterval else { return }
        lastTriggeredTime = now
        onAction(action)
    }

    func unregisterAll() {
        for ref in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()

        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
            eventTap = nil
        }
        if let source = eventTapSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            eventTapSource = nil
        }
        if let globalKeyMonitor {
            NSEvent.removeMonitor(globalKeyMonitor)
            self.globalKeyMonitor = nil
        }
    }

    private func installEventTapIfPossible() {
        guard eventTap == nil, AXIsProcessTrusted() else { return }

        let mask = CGEventMask(1) << CGEventType.keyDown.rawValue
        let callback: CGEventTapCallBack = { _, type, event, userData -> Unmanaged<CGEvent>? in
            guard let userData else { return Unmanaged.passUnretained(event) }
            let manager = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()

            if type == .tapDisabledByTimeout {
                if let tap = manager.eventTap {
                    CGEvent.tapEnable(tap: tap, enable: true)
                }
                return Unmanaged.passUnretained(event)
            }
            if type == .tapDisabledByUserInput {
                if AXIsProcessTrusted(), let tap = manager.eventTap {
                    CGEvent.tapEnable(tap: tap, enable: true)
                }
                return Unmanaged.passUnretained(event)
            }
            guard type == .keyDown else {
                return Unmanaged.passUnretained(event)
            }
            guard event.getIntegerValueField(.keyboardEventAutorepeat) == 0 else {
                return Unmanaged.passUnretained(event)
            }

            let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
            let modifiers = event.flags.intersection([.maskCommand, .maskAlternate, .maskControl, .maskShift])
            if keyCode == Int64(kVK_ANSI_S) && modifiers == .maskAlternate {
                DispatchQueue.main.async {
                    manager.dispatchAction(.toggleSidebar)
                }
                return nil
            }
            return Unmanaged.passUnretained(event)
        }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            return
        }

        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else {
            CFMachPortInvalidate(tap)
            return
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        eventTap = tap
        eventTapSource = source
    }

    private func installGlobalKeyMonitorFallback() {
        guard globalKeyMonitor == nil else { return }
        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard !event.isARepeat else { return }
            let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
            if event.keyCode == UInt16(kVK_ANSI_S), modifiers == .option {
                DispatchQueue.main.async {
                    self?.dispatchAction(.toggleSidebar)
                }
            }
        }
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
                manager.dispatchAction(action)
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
