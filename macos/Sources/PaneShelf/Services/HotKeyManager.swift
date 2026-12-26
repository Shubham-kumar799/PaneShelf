import AppKit
import ApplicationServices
import Carbon.HIToolbox
import CoreGraphics
import Foundation
import PaneShelfCore

extension HotKeyModifiers {
    var carbonFlags: UInt32 {
        var flags: UInt32 = 0
        if contains(.command) { flags |= UInt32(cmdKey) }
        if contains(.option) { flags |= UInt32(optionKey) }
        if contains(.control) { flags |= UInt32(controlKey) }
        if contains(.shift) { flags |= UInt32(shiftKey) }
        return flags
    }

    var cgEventFlags: CGEventFlags {
        var flags: CGEventFlags = []
        if contains(.command) { flags.insert(.maskCommand) }
        if contains(.option) { flags.insert(.maskAlternate) }
        if contains(.control) { flags.insert(.maskControl) }
        if contains(.shift) { flags.insert(.maskShift) }
        return flags
    }

    var nsEventModifierFlags: NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if contains(.command) { flags.insert(.command) }
        if contains(.option) { flags.insert(.option) }
        if contains(.control) { flags.insert(.control) }
        if contains(.shift) { flags.insert(.shift) }
        return flags
    }

    init(nsEventModifierFlags: NSEvent.ModifierFlags) {
        var result: HotKeyModifiers = []
        if nsEventModifierFlags.contains(.command) { result.insert(.command) }
        if nsEventModifierFlags.contains(.option) { result.insert(.option) }
        if nsEventModifierFlags.contains(.control) { result.insert(.control) }
        if nsEventModifierFlags.contains(.shift) { result.insert(.shift) }
        self = result
    }
}

enum HotKeyAction: UInt32 {
    case toggleSidebar = 1
}

final class HotKeyManager {
    private var hotKeyRefs: [EventHotKeyRef] = []
    private var eventHandlerRef: EventHandlerRef?
    private var eventTap: CFMachPort?
    private var eventTapSource: CFRunLoopSource?
    private var globalKeyMonitor: Any?
    private var wakeRetryTask: Task<Void, Never>?
    private var toggleShortcut: HotKeyShortcut? = .defaultToggleSidebar
    private var isSuspended = false
    private var lastTriggeredTime: CFAbsoluteTime = 0
    private let onAction: (HotKeyAction) -> Void

    private static let signature: OSType = fourCharCode("PNSF")
    private static let debounceInterval: CFAbsoluteTime = 0.25

    init(onAction: @escaping (HotKeyAction) -> Void) {
        self.onAction = onAction
        installHandler()
    }

    deinit {
        wakeRetryTask?.cancel()
        unregisterAll()
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
        }
    }

    func setToggleShortcut(_ shortcut: HotKeyShortcut?) {
        toggleShortcut = shortcut
        registerAll()
    }

    func setSuspended(_ suspended: Bool) {
        isSuspended = suspended
        registerAll()
    }

    func registerAll() {
        unregisterAll()
        guard !isSuspended, let shortcut = toggleShortcut, shortcut.isValid else {
            return
        }
        // Zero-permission Carbon fallback
        register(
            keyCode: UInt32(shortcut.keyCode),
            modifiers: shortcut.modifiers.carbonFlags,
            id: .toggleSidebar
        )
        installEventTapIfPossible()
        if eventTap == nil {
            installGlobalKeyMonitorFallback()
        }
    }

    func refreshEventTapIfNeeded() {
        guard !isSuspended,
              let shortcut = toggleShortcut, shortcut.isValid,
              eventTap == nil,
              AXIsProcessTrusted() else { return }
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
        wakeRetryTask?.cancel()
        guard !isSuspended, let shortcut = toggleShortcut, shortcut.isValid else {
            return
        }
        // Always tear down and recreate Carbon hotkey + CGEventTap after sleep/wake
        // so stale zombie taps never silently drop global shortcuts.
        registerAll()
        wakeRetryTask = Task { [weak self] in
            for delayNs in [UInt64(800_000_000), UInt64(2_500_000_000)] {
                try? await Task.sleep(nanoseconds: delayNs)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard let self, !self.isSuspended,
                          let current = self.toggleShortcut, current.isValid else { return }
                    self.registerAll()
                }
            }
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
            guard type == .keyDown,
                  !manager.isSuspended,
                  let shortcut = manager.toggleShortcut,
                  shortcut.isValid else {
                return Unmanaged.passUnretained(event)
            }
            guard event.getIntegerValueField(.keyboardEventAutorepeat) == 0 else {
                return Unmanaged.passUnretained(event)
            }

            let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
            let modifiers = event.flags.intersection([.maskCommand, .maskAlternate, .maskControl, .maskShift])
            if keyCode == Int64(shortcut.keyCode) && modifiers == shortcut.modifiers.cgEventFlags {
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
            guard let self,
                  !self.isSuspended,
                  let shortcut = self.toggleShortcut,
                  shortcut.isValid,
                  !event.isARepeat else { return }
            let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
            if event.keyCode == shortcut.keyCode, modifiers == shortcut.modifiers.nsEventModifierFlags {
                DispatchQueue.main.async {
                    self.dispatchAction(.toggleSidebar)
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
