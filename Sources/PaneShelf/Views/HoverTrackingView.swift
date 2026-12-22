import AppKit
import SwiftUI

@MainActor
final class HoverCoordinator {
    static let shared = HoverCoordinator()

    private struct WeakEntry {
        weak var view: HoverTrackingNSView?
    }

    private var entries: [ObjectIdentifier: WeakEntry] = [:]
    private var watchdogTimer: Timer?

    func register(_ view: HoverTrackingNSView) {
        entries[ObjectIdentifier(view)] = WeakEntry(view: view)
    }

    func unregister(_ view: HoverTrackingNSView) {
        entries.removeValue(forKey: ObjectIdentifier(view))
        updateWatchdogState(window: view.window)
    }

    func update(in window: NSWindow?) {
        guard let window, window.isVisible, window.attachedSheet == nil else {
            clearHover(in: window)
            return
        }
        let mouseInScreen = NSEvent.mouseLocation
        guard window.frame.contains(mouseInScreen) else {
            clearHover(in: window)
            return
        }

        let mouseInWindow = window.convertPoint(fromScreen: mouseInScreen)
        var exiting: [HoverTrackingNSView] = []
        var entering: [HoverTrackingNSView] = []
        var deadKeys: [ObjectIdentifier] = []
        var anyHoveredInWindow = false

        for (id, entry) in entries {
            guard let view = entry.view else {
                deadKeys.append(id)
                continue
            }
            guard view.window === window else { continue }

            let visible = view.visibleRect
            let inside = !visible.isEmpty && visible.contains(view.convert(mouseInWindow, from: nil))
            if inside {
                anyHoveredInWindow = true
                if !view.isCurrentlyHovering {
                    entering.append(view)
                }
            } else if view.isCurrentlyHovering {
                exiting.append(view)
            }
        }

        for id in deadKeys {
            entries.removeValue(forKey: id)
        }

        for view in exiting {
            view.applyHoverState(false)
        }
        for view in entering {
            view.applyHoverState(true)
        }

        if anyHoveredInWindow {
            startWatchdogIfNeeded(for: window)
        } else {
            stopWatchdog()
        }
    }

    func clearHover(in window: NSWindow?) {
        var deadKeys: [ObjectIdentifier] = []
        var anyStillHovered = false

        for (id, entry) in entries {
            guard let view = entry.view else {
                deadKeys.append(id)
                continue
            }
            if window == nil || view.window === window || view.window == nil {
                if view.isCurrentlyHovering {
                    view.applyHoverState(false)
                }
            } else if view.isCurrentlyHovering {
                anyStillHovered = true
            }
        }

        for id in deadKeys {
            entries.removeValue(forKey: id)
        }

        if !anyStillHovered {
            stopWatchdog()
        }
    }

    private func updateWatchdogState(window: NSWindow?) {
        let anyHovered = entries.values.contains { $0.view?.isCurrentlyHovering == true }
        if anyHovered, let window {
            startWatchdogIfNeeded(for: window)
        } else if !anyHovered {
            stopWatchdog()
        }
    }

    private func startWatchdogIfNeeded(for window: NSWindow) {
        guard watchdogTimer == nil else { return }
        let timer = Timer(timeInterval: 0.15, repeats: true) { [weak self, weak window] _ in
            Task { @MainActor in
                guard let self else { return }
                guard let window, window.isVisible, window.attachedSheet == nil else {
                    self.clearHover(in: window)
                    return
                }
                if !window.frame.contains(NSEvent.mouseLocation) {
                    self.clearHover(in: window)
                }
            }
        }
        timer.tolerance = 0.03
        RunLoop.main.add(timer, forMode: .common)
        watchdogTimer = timer
    }

    private func stopWatchdog() {
        watchdogTimer?.invalidate()
        watchdogTimer = nil
    }
}

final class HoverTrackingNSView: NSView {
    var onHoverChanged: ((Bool) -> Void)?
    private(set) var isCurrentlyHovering = false

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            HoverCoordinator.shared.unregister(self)
            if isCurrentlyHovering {
                isCurrentlyHovering = false
                let callback = onHoverChanged
                DispatchQueue.main.async {
                    callback?(false)
                }
            }
        } else {
            HoverCoordinator.shared.register(self)
            DispatchQueue.main.async { [weak self] in
                guard let self, let window = self.window else { return }
                HoverCoordinator.shared.update(in: window)
            }
        }
    }

    func applyHoverState(_ hovering: Bool) {
        guard isCurrentlyHovering != hovering else { return }
        isCurrentlyHovering = hovering
        onHoverChanged?(hovering)
    }

    func tearDown() {
        HoverCoordinator.shared.unregister(self)
        onHoverChanged = nil
        isCurrentlyHovering = false
    }
}

private struct HoverTrackingRepresentable: NSViewRepresentable {
    let onHoverChanged: (Bool) -> Void

    func makeNSView(context: Context) -> HoverTrackingNSView {
        let view = HoverTrackingNSView()
        view.onHoverChanged = onHoverChanged
        HoverCoordinator.shared.register(view)
        return view
    }

    func updateNSView(_ nsView: HoverTrackingNSView, context: Context) {
        nsView.onHoverChanged = onHoverChanged
        HoverCoordinator.shared.register(nsView)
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
