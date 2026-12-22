import AppKit
import SwiftUI

final class HoverTrackingNSView: NSView {
    var onHoverChanged: ((Bool) -> Void)?
    private var trackingArea: NSTrackingArea?
    private var isCurrentlyHovering = false

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
        syncHoverStateWithCurrentMouse()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            setHovering(false)
        } else {
            syncHoverStateWithCurrentMouse()
        }
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        setHovering(true)
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        if !isCurrentlyHovering {
            syncHoverStateWithCurrentMouse()
        }
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        setHovering(false)
    }

    func syncHoverStateWithCurrentMouse() {
        guard let window, window.isVisible else {
            setHovering(false)
            return
        }
        let mouseInScreen = NSEvent.mouseLocation
        guard window.frame.contains(mouseInScreen) else {
            setHovering(false)
            return
        }
        let mouseInWindow = window.convertPoint(fromScreen: mouseInScreen)
        let mouseInView = convert(mouseInWindow, from: nil)
        setHovering(visibleRect.contains(mouseInView))
    }

    func tearDown() {
        onHoverChanged = nil
        if let existing = trackingArea {
            removeTrackingArea(existing)
            trackingArea = nil
        }
        isCurrentlyHovering = false
    }

    private func setHovering(_ hovering: Bool) {
        guard isCurrentlyHovering != hovering else { return }
        isCurrentlyHovering = hovering
        let callback = onHoverChanged
        DispatchQueue.main.async {
            callback?(hovering)
        }
    }
}

private struct HoverTrackingRepresentable: NSViewRepresentable {
    let onHoverChanged: (Bool) -> Void

    func makeNSView(context: Context) -> HoverTrackingNSView {
        let view = HoverTrackingNSView()
        view.onHoverChanged = onHoverChanged
        return view
    }

    func updateNSView(_ nsView: HoverTrackingNSView, context: Context) {
        nsView.onHoverChanged = onHoverChanged
        nsView.syncHoverStateWithCurrentMouse()
    }

    static func dismantleNSView(_ nsView: HoverTrackingNSView, coordinator: ()) {
        nsView.tearDown()
    }
}

extension View {
    func onAlwaysHover(_ perform: @escaping (Bool) -> Void) -> some View {
        background(HoverTrackingRepresentable(onHoverChanged: perform))
    }
}
