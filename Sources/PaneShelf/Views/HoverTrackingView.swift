import AppKit
import PaneShelfCore
import SwiftUI

enum HoverCoordinateSpace {
    static let name = "PaneShelfSidebar"
}

@MainActor
final class HoverCoordinator {
    static let shared = HoverCoordinator()

    private var frames: [UUID: HoverTargetRect] = [:]
    private var callbacks: [UUID: (Bool) -> Void] = [:]
    private var scrollViewport: ScreenRect?
    private var hoveredID: UUID?
    private weak var trackedWindow: NSWindow?
    private var watchdogTimer: Timer?
    private var pendingReevaluation = false

    func register(id: UUID, onChange: @escaping (Bool) -> Void) {
        callbacks[id] = onChange
        scheduleReevaluation()
    }

    func unregister(id: UUID) {
        callbacks.removeValue(forKey: id)
        frames.removeValue(forKey: id)
        if hoveredID == id {
            hoveredID = nil
            stopWatchdog()
            scheduleReevaluation()
        }
    }

    func updateFrame(id: UUID, rect: CGRect, clippedToScrollViewport: Bool) {
        guard !rect.isNull, !rect.isInfinite else { return }
        let next = HoverTargetRect(
            id: id,
            rect: ScreenRect(
                x: Double(rect.origin.x),
                y: Double(rect.origin.y),
                width: Double(rect.size.width),
                height: Double(rect.size.height)
            ),
            clippedToScrollViewport: clippedToScrollViewport
        )
        guard frames[id] != next else { return }
        frames[id] = next
        scheduleReevaluation()
    }

    func setScrollViewport(_ rect: CGRect) {
        guard !rect.isNull, !rect.isInfinite else { return }
        let next = ScreenRect(
            x: Double(rect.origin.x),
            y: Double(rect.origin.y),
            width: Double(rect.size.width),
            height: Double(rect.size.height)
        )
        guard scrollViewport != next else { return }
        scrollViewport = next
        scheduleReevaluation()
    }

    func update(in window: NSWindow?) {
        guard let window else {
            clearHover(in: nil)
            return
        }
        trackedWindow = window

        guard window.isVisible, window.attachedSheet == nil else {
            clearHover(in: window)
            return
        }
        let mouseInScreen = NSEvent.mouseLocation
        guard window.frame.contains(mouseInScreen) else {
            clearHover(in: window)
            return
        }

        let mouseInWindow = window.convertPoint(fromScreen: mouseInScreen)
        let panelHeight = Double(window.contentView?.bounds.height ?? window.frame.height)
        let pointer = HoverHitTester.topLeftPointer(
            mouseInWindow: ScreenPoint(x: Double(mouseInWindow.x), y: Double(mouseInWindow.y)),
            panelHeight: panelHeight
        )
        let activeTargets = frames.values.filter { callbacks[$0.id] != nil }
        let nextID = HoverHitTester.hitTest(
            pointer: pointer,
            targets: activeTargets,
            scrollViewport: scrollViewport
        )
        applyHoveredID(nextID, in: window)
    }

    func clearHover(in window: NSWindow?) {
        if let window, let trackedWindow, trackedWindow !== window {
            return
        }
        if let previousID = hoveredID {
            hoveredID = nil
            callbacks[previousID]?(false)
        }
        frames = frames.filter { callbacks[$0.key] != nil }
        stopWatchdog()
    }

    private func applyHoveredID(_ nextID: UUID?, in window: NSWindow) {
        if nextID != hoveredID {
            let previousID = hoveredID
            if let previousID {
                callbacks[previousID]?(false)
            }
            hoveredID = nextID
            if let nextID {
                callbacks[nextID]?(true)
            }
        }
        if hoveredID != nil {
            startWatchdogIfNeeded(for: window)
        } else {
            stopWatchdog()
        }
    }

    private func scheduleReevaluation() {
        guard !pendingReevaluation else { return }
        guard let window = trackedWindow,
              window.isVisible,
              window.attachedSheet == nil,
              window.frame.contains(NSEvent.mouseLocation) else {
            return
        }
        pendingReevaluation = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.pendingReevaluation = false
            self.update(in: self.trackedWindow)
        }
    }

    private func startWatchdogIfNeeded(for window: NSWindow) {
        guard watchdogTimer == nil else { return }
        let timer = Timer(timeInterval: 0.15, repeats: true) { [weak self, weak window] _ in
            Task { @MainActor in
                self?.update(in: window)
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

private struct AlwaysHoverModifier: ViewModifier {
    let clippedToScrollViewport: Bool
    let onHoverChanged: (Bool) -> Void

    @State private var hoverID = UUID()

    @ViewBuilder
    func body(content: Content) -> some View {
        let base = content
            .onAppear {
                HoverCoordinator.shared.register(id: hoverID, onChange: onHoverChanged)
            }
            .onDisappear {
                HoverCoordinator.shared.unregister(id: hoverID)
                onHoverChanged(false)
            }

        if #available(macOS 15.0, *) {
            base.onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: CoordinateSpace.named(HoverCoordinateSpace.name))
            } action: { newRect in
                HoverCoordinator.shared.updateFrame(
                    id: hoverID,
                    rect: newRect,
                    clippedToScrollViewport: clippedToScrollViewport
                )
            }
        } else {
            base.background(
                GeometryReader { proxy in
                    let frame = proxy.frame(in: CoordinateSpace.named(HoverCoordinateSpace.name))
                    Color.clear
                        .onAppear {
                            HoverCoordinator.shared.updateFrame(
                                id: hoverID,
                                rect: frame,
                                clippedToScrollViewport: clippedToScrollViewport
                            )
                        }
                        .onChange(of: frame) { _, newFrame in
                            HoverCoordinator.shared.updateFrame(
                                id: hoverID,
                                rect: newFrame,
                                clippedToScrollViewport: clippedToScrollViewport
                            )
                        }
                }
            )
        }
    }
}

private struct ScrollViewportReporterModifier: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content.onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: CoordinateSpace.named(HoverCoordinateSpace.name))
            } action: { newRect in
                HoverCoordinator.shared.setScrollViewport(newRect)
            }
        } else {
            content.background(
                GeometryReader { proxy in
                    let frame = proxy.frame(in: CoordinateSpace.named(HoverCoordinateSpace.name))
                    Color.clear
                        .onAppear {
                            HoverCoordinator.shared.setScrollViewport(frame)
                        }
                        .onChange(of: frame) { _, newFrame in
                            HoverCoordinator.shared.setScrollViewport(newFrame)
                        }
                }
            )
        }
    }
}

extension View {
    func onAlwaysHover(clippedToScrollViewport: Bool = true, _ perform: @escaping (Bool) -> Void) -> some View {
        modifier(AlwaysHoverModifier(clippedToScrollViewport: clippedToScrollViewport, onHoverChanged: perform))
    }

    func reportHoverScrollViewport() -> some View {
        modifier(ScrollViewportReporterModifier())
    }
}
