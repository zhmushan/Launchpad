//
//  WindowController.swift
//  Launchpad
//

import AppKit
import SwiftUI

@MainActor
final class WindowController {
    private var window: LaunchpadWindow?
    private let viewModel: LaunchpadViewModel

    private var escapeMonitor: Any?
    private var scrollMonitor: Any?
    private var keyMonitor: Any?

    private let showDuration: TimeInterval = AnimationConstants.launchpadShowDuration
    private let hideDuration: TimeInterval = AnimationConstants.launchpadHideDuration

    // Mouse wheel tuning: accumulate small horizontal deltas, then apply one page turn
    // and enter a short cooldown so one stronger wheel action won't jump multiple pages.
    private var mouseHorizontalAccumulator: CGFloat = 0
    private var mouseAccumulatorUpdatedAt: Date = .distantPast
    private var mouseCooldownUntil: Date = .distantPast
    private let mouseNoiseFloor: CGFloat = 1.2
    private let mouseTriggerDistance: CGFloat = 6.5
    private let mouseBurstWindow: TimeInterval = 0.12
    private let mouseCooldown: TimeInterval = 0.24

    // Trackpad tuning: one page turn per gesture lifecycle, unlocked as soon as
    // a new gesture begins (phase .began / .mayBegin) to allow rapid consecutive swipes.
    private var trackpadDidPageForCurrentGesture = false
    private var trackpadHorizontalAccumulator: CGFloat = 0
    private let trackpadTriggerDistance: CGFloat = 18

    init(viewModel: LaunchpadViewModel) {
        self.viewModel = viewModel
    }

    func showWindow() {
        guard let screen = currentScreen() else { return }
        removeMonitors()

        if window == nil {
            let launchpadWindow = LaunchpadWindow(
                contentRect: screen.frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )

            launchpadWindow.isOpaque = false
            launchpadWindow.backgroundColor = .clear
            launchpadWindow.hasShadow = false
            launchpadWindow.level = .statusBar
            launchpadWindow.animationBehavior = .none
            launchpadWindow.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            launchpadWindow.isReleasedWhenClosed = false

            let rootView = LaunchpadRootView(viewModel: viewModel) { [weak self] in
                self?.hideWindow()
            }

            let hostingView = NSHostingView(rootView: rootView)
            hostingView.autoresizingMask = [.width, .height]
            launchpadWindow.contentView = hostingView

            window = launchpadWindow
        }

        guard let window else { return }
        window.animations = [:]
        window.setFrame(screen.frame, display: true)
        window.alphaValue = 0
        window.orderFrontRegardless()
        window.makeKey()

        NSApp.activate(ignoringOtherApps: true)
        viewModel.show()

        NSAnimationContext.runAnimationGroup { context in
            context.duration = showDuration
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 0.84, 0.22, 1.0)
            window.animator().alphaValue = 1
        } completionHandler: { [weak window] in
            guard let window else { return }
            window.alphaValue = 1
        }

        installMonitors()
    }

    func hideWindow() {
        removeMonitors()

        viewModel.hide()

        guard let window else { return }
        let targetWindow = window

        NSAnimationContext.runAnimationGroup { context in
            context.duration = hideDuration
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.4, 0.0, 1.0, 1.0)
            targetWindow.animator().alphaValue = 0
        } completionHandler: { [weak targetWindow] in
            guard let targetWindow else { return }
            guard targetWindow.alphaValue <= 0.001 else { return }
            targetWindow.orderOut(nil)
            targetWindow.alphaValue = 1
        }
    }

    private func currentScreen() -> NSScreen? {
        let mouseLocation = NSEvent.mouseLocation
        return NSScreen.screens.first(where: { $0.frame.contains(mouseLocation) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
    }

    private func installMonitors() {
        escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if event.keyCode == 53 {
                self.handleEscape()
                return nil
            }
            return event
        }

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            guard self.viewModel.expandedFolder == nil,
                  self.viewModel.searchText.isEmpty else {
                return event
            }

            switch event.keyCode {
            case 123: // left arrow
                self.viewModel.previousPage()
                return nil
            case 124: // right arrow
                self.viewModel.nextPage()
                return nil
            default:
                return event
            }
        }

        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self else { return event }
            guard self.viewModel.expandedFolder == nil,
                  self.viewModel.searchText.isEmpty else {
                return event
            }

            let horizontal = event.scrollingDeltaX
            guard abs(horizontal) > 0 else {
                return event
            }

            let hasTrackpadPhases = event.phase != [] || event.momentumPhase != []
            if hasTrackpadPhases {
                self.handleTrackpadHorizontalScroll(event: event, deltaX: horizontal)
            } else {
                self.handleMouseHorizontalScroll(deltaX: horizontal, now: Date())
            }

            return nil
        }
    }

    private func removeMonitors() {
        if let escapeMonitor {
            NSEvent.removeMonitor(escapeMonitor)
            self.escapeMonitor = nil
        }

        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }

        if let scrollMonitor {
            NSEvent.removeMonitor(scrollMonitor)
            self.scrollMonitor = nil
        }

        resetScrollPagingState()
    }

    private func handleEscape() {
        if viewModel.expandedFolder != nil {
            viewModel.closeFolder()
        } else if !viewModel.searchText.isEmpty {
            viewModel.searchText = ""
        } else {
            hideWindow()
        }
    }

    private func handleTrackpadHorizontalScroll(event: NSEvent, deltaX: CGFloat) {
        if event.phase == .mayBegin || event.phase == .began {
            trackpadDidPageForCurrentGesture = false
            trackpadHorizontalAccumulator = 0
        }

        if trackpadDidPageForCurrentGesture {
            if event.phase == .ended || event.phase == .cancelled || event.momentumPhase == .ended {
                trackpadDidPageForCurrentGesture = false
                trackpadHorizontalAccumulator = 0
            }
            return
        }

        trackpadHorizontalAccumulator += deltaX

        if abs(trackpadHorizontalAccumulator) >= trackpadTriggerDistance {
            pageByHorizontalDelta(trackpadHorizontalAccumulator)
            trackpadDidPageForCurrentGesture = true
            trackpadHorizontalAccumulator = 0
        }

        if event.phase == .ended || event.phase == .cancelled || event.momentumPhase == .ended {
            trackpadDidPageForCurrentGesture = false
            trackpadHorizontalAccumulator = 0
        }
    }

    private func handleMouseHorizontalScroll(deltaX: CGFloat, now: Date) {
        guard abs(deltaX) >= mouseNoiseFloor else { return }

        if now < mouseCooldownUntil {
            return
        }

        if now.timeIntervalSince(mouseAccumulatorUpdatedAt) > mouseBurstWindow {
            mouseHorizontalAccumulator = 0
        }
        mouseAccumulatorUpdatedAt = now

        if mouseHorizontalAccumulator == 0 || (mouseHorizontalAccumulator > 0) == (deltaX > 0) {
            mouseHorizontalAccumulator += deltaX
        } else {
            mouseHorizontalAccumulator = deltaX
        }

        guard abs(mouseHorizontalAccumulator) >= mouseTriggerDistance else {
            return
        }

        pageByHorizontalDelta(mouseHorizontalAccumulator)
        mouseHorizontalAccumulator = 0
        mouseCooldownUntil = now.addingTimeInterval(mouseCooldown)
    }

    private func pageByHorizontalDelta(_ deltaX: CGFloat) {
        if deltaX > 0 {
            viewModel.previousPage()
        } else {
            viewModel.nextPage()
        }
    }

    private func resetScrollPagingState() {
        mouseHorizontalAccumulator = 0
        mouseAccumulatorUpdatedAt = .distantPast
        mouseCooldownUntil = .distantPast

        trackpadDidPageForCurrentGesture = false
        trackpadHorizontalAccumulator = 0
    }
}

private final class LaunchpadWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}
