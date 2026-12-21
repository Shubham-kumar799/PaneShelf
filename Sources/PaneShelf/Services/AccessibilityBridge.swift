import AppKit
import ApplicationServices

@_silgen_name("_AXUIElementGetWindow")
private func _AXUIElementGetWindow(_ element: AXUIElement, _ out: UnsafeMutablePointer<CGWindowID>) -> AXError

enum AccessibilityBridge {
    static func isTrusted(prompt: Bool) -> Bool {
        let cfPrompt: CFBoolean = prompt ? kCFBooleanTrue : kCFBooleanFalse
        let options = ["AXTrustedCheckOptionPrompt" as CFString: cfPrompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    static func openAccessibilitySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    static func openScreenRecordingSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    static func windowID(for element: AXUIElement) -> CGWindowID? {
        var wid: CGWindowID = 0
        let err = _AXUIElementGetWindow(element, &wid)
        if err == .success && wid != 0 {
            return wid
        }
        return nil
    }

    static func copyRawAttribute(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        guard error == .success else { return nil }
        return value
    }

    static func copyStringAttribute(_ element: AXUIElement, _ attribute: String) -> String? {
        guard let raw = copyRawAttribute(element, attribute) else { return nil }
        return raw as? String
    }

    static func copyBoolAttribute(_ element: AXUIElement, _ attribute: String) -> Bool? {
        guard let raw = copyRawAttribute(element, attribute) else { return nil }
        if let number = raw as? NSNumber {
            return number.boolValue
        }
        return nil
    }

    static func copyPointAttribute(_ element: AXUIElement, _ attribute: String) -> CGPoint? {
        guard let raw = copyRawAttribute(element, attribute),
              CFGetTypeID(raw) == AXValueGetTypeID() else {
            return nil
        }
        let axValue = raw as! AXValue
        var point = CGPoint.zero
        guard AXValueGetValue(axValue, .cgPoint, &point) else { return nil }
        return point
    }

    static func copySizeAttribute(_ element: AXUIElement, _ attribute: String) -> CGSize? {
        guard let raw = copyRawAttribute(element, attribute),
              CFGetTypeID(raw) == AXValueGetTypeID() else {
            return nil
        }
        let axValue = raw as! AXValue
        var size = CGSize.zero
        guard AXValueGetValue(axValue, .cgSize, &size) else { return nil }
        return size
    }

    static func copyElementAttribute(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
        guard let raw = copyRawAttribute(element, attribute),
              CFGetTypeID(raw) == AXUIElementGetTypeID() else {
            return nil
        }
        return (raw as! AXUIElement)
    }

    static func copyElementsAttribute(_ element: AXUIElement, _ attribute: String) -> [AXUIElement] {
        guard let raw = copyRawAttribute(element, attribute) else { return [] }
        return raw as? [AXUIElement] ?? []
    }

    @discardableResult
    static func setPointAttribute(_ element: AXUIElement, _ attribute: String, value: CGPoint) -> Bool {
        var mutable = value
        guard let axValue = AXValueCreate(.cgPoint, &mutable) else { return false }
        return AXUIElementSetAttributeValue(element, attribute as CFString, axValue) == .success
    }

    @discardableResult
    static func setSizeAttribute(_ element: AXUIElement, _ attribute: String, value: CGSize) -> Bool {
        var mutable = value
        guard let axValue = AXValueCreate(.cgSize, &mutable) else { return false }
        return AXUIElementSetAttributeValue(element, attribute as CFString, axValue) == .success
    }

    @discardableResult
    static func setBoolAttribute(_ element: AXUIElement, _ attribute: String, value: Bool) -> Bool {
        let cfValue: CFBoolean = value ? kCFBooleanTrue : kCFBooleanFalse
        return AXUIElementSetAttributeValue(element, attribute as CFString, cfValue) == .success
    }

    @discardableResult
    static func performAction(_ element: AXUIElement, _ action: String) -> Bool {
        AXUIElementPerformAction(element, action as CFString) == .success
    }
}
