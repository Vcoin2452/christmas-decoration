import AppKit
import Foundation

private final class OverlayWindow: NSWindow {
    override var canBecomeKey: Bool {
        return !ignoresMouseEvents
    }
}

final class OverlayManager {
    var onShovelModeChanged: ((Bool) -> Void)?
    private(set) var isShovelMode = false

    private var windows: [OverlayWindow] = []
    private var views: [DecorationView] = []
    private var timer: Timer?
    private var currentFPS: Double = 0
    private var lastTickTime: CFAbsoluteTime = CFAbsoluteTimeGetCurrent()
    private var windowPollAccumulator: Double = 1.0 // Trigger immediate initial poll
    private var dragBoostRemaining: Double = 0.0

    private var isScreenAsleep = false
    private var isScreenLocked = false
    private var cursorHidden = false

    init() {
        setupObservers()
        rebuildWindows()
        updateAnimationState()
    }

    deinit {
        setShovelMode(false)
        stopTimer()
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        DistributedNotificationCenter.default().removeObserver(self)
    }

    func applySettings() {
        let enabled = AppSettings.shared.isEnabled
        if !enabled && isShovelMode {
            setShovelMode(false)
        }
        for window in windows {
            if enabled {
                window.orderFrontRegardless()
            } else {
                window.orderOut(nil)
            }
        }
        for view in views {
            view.syncSettings()
        }
        windowPollAccumulator = 1.0
        updateAnimationState()
    }

    func clearSnow() {
        for view in views {
            view.clearSnow()
        }
    }

    func triggerFlurry() {
        for view in views {
            view.triggerFlurry()
        }
    }

    func toggleShovelMode() {
        setShovelMode(!isShovelMode)
    }

    func setShovelMode(_ active: Bool) {
        guard isShovelMode != active else { return }
        if active && !AppSettings.shared.isEnabled {
            AppSettings.shared.isEnabled = true
        }

        isShovelMode = active

        for (idx, window) in windows.enumerated() {
            window.ignoresMouseEvents = !active
            window.acceptsMouseMovedEvents = active
            views[idx].setShovelMode(active)
        }

        if active {
            NSApp.activate(ignoringOtherApps: true)
            if let primaryWin = windows.first {
                primaryWin.makeKeyAndOrderFront(nil)
                primaryWin.makeFirstResponder(views.first)
            }
            if !cursorHidden {
                NSCursor.hide()
                cursorHidden = true
            }
        } else {
            if cursorHidden {
                NSCursor.unhide()
                cursorHidden = false
            }
        }

        updateAnimationState()
        onShovelModeChanged?(active)
    }

    func shutdown() {
        setShovelMode(false)
        stopTimer()
        for window in windows {
            window.orderOut(nil)
            window.close()
        }
        windows.removeAll()
        views.removeAll()
    }

    private func setupObservers() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(powerStateChanged),
            name: Notification.Name.NSProcessInfoPowerStateDidChange,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appResignedActive),
            name: NSApplication.willResignActiveNotification,
            object: nil
        )

        let wsCenter = NSWorkspace.shared.notificationCenter
        wsCenter.addObserver(
            self,
            selector: #selector(screenDidSleep),
            name: NSWorkspace.screensDidSleepNotification,
            object: nil
        )
        wsCenter.addObserver(
            self,
            selector: #selector(screenDidWake),
            name: NSWorkspace.screensDidWakeNotification,
            object: nil
        )

        let distCenter = DistributedNotificationCenter.default()
        distCenter.addObserver(
            self,
            selector: #selector(screenDidLock),
            name: Notification.Name("com.apple.screenIsLocked"),
            object: nil
        )
        distCenter.addObserver(
            self,
            selector: #selector(screenDidUnlock),
            name: Notification.Name("com.apple.screenIsUnlocked"),
            object: nil
        )
    }

    @objc private func appResignedActive() {
        if isShovelMode {
            setShovelMode(false)
        }
    }

    @objc private func screensChanged() {
        if isShovelMode {
            setShovelMode(false)
        }
        rebuildWindows()
        updateAnimationState()
    }

    @objc private func powerStateChanged() {
        DispatchQueue.main.async { [weak self] in
            self?.updateAnimationState()
        }
    }

    @objc private func screenDidSleep() {
        isScreenAsleep = true
        if isShovelMode { setShovelMode(false) }
        updateAnimationState()
    }

    @objc private func screenDidWake() {
        isScreenAsleep = false
        updateAnimationState()
    }

    @objc private func screenDidLock() {
        isScreenLocked = true
        if isShovelMode { setShovelMode(false) }
        updateAnimationState()
    }

    @objc private func screenDidUnlock() {
        isScreenLocked = false
        updateAnimationState()
    }

    private func rebuildWindows() {
        for window in windows {
            window.orderOut(nil)
            window.close()
        }
        windows.removeAll()
        views.removeAll()

        let enabled = AppSettings.shared.isEnabled

        for screen in NSScreen.screens {
            let frame = screen.frame
            let visible = screen.visibleFrame
            let menuBarHeight = max(0, frame.maxY - visible.maxY)

            let window = OverlayWindow(
                contentRect: frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false,
                screen: screen
            )
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.ignoresMouseEvents = !isShovelMode
            window.acceptsMouseMovedEvents = isShovelMode
            window.isReleasedWhenClosed = false
            window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.floatingWindow)))
            window.collectionBehavior = [
                .canJoinAllSpaces,
                .stationary,
                .ignoresCycle,
                .fullScreenAuxiliary
            ]

            let contentView = DecorationView(frame: NSRect(origin: .zero, size: frame.size))
            let isPrimary = (screen == NSScreen.main) || (screen == NSScreen.screens.first)
            contentView.configure(topInset: menuBarHeight, isPrimaryScreen: isPrimary)
            contentView.onExitShovelMode = { [weak self] in
                self?.setShovelMode(false)
            }
            window.contentView = contentView

            if enabled {
                window.orderFrontRegardless()
            }

            windows.append(window)
            views.append(contentView)
        }
    }

    private func updateAnimationState() {
        guard (AppSettings.shared.needsAnimation || isShovelMode),
              !isScreenAsleep,
              !isScreenLocked else {
            stopTimer()
            return
        }

        let isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        let targetFPS: Double
        if dragBoostRemaining > 0 {
            targetFPS = 60.0
        } else if isShovelMode {
            targetFPS = 30.0
        } else {
            targetFPS = isLowPower ? 15.0 : 24.0
        }

        if timer != nil && abs(currentFPS - targetFPS) < 0.5 {
            return
        }

        stopTimer()
        currentFPS = targetFPS
        let interval = 1.0 / targetFPS

        lastTickTime = CFAbsoluteTimeGetCurrent()
        let newTimer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            self?.tick()
        }
        // Zero tolerance during active 60 FPS window drag for silky tracking; coalesced when idle
        newTimer.tolerance = (targetFPS >= 50.0) ? 0.0 : interval * 0.35
        RunLoop.main.add(newTimer, forMode: .common)
        timer = newTimer
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
        currentFPS = 0
    }

    private func tick() {
        let now = CFAbsoluteTimeGetCurrent()
        let dt = now - lastTickTime
        lastTickTime = now

        // Adaptive window tracking:
        // - While left mouse button is held (dragging/resizing) or right after a window moved: 60 FPS live tracking!
        // - When idle: lightweight 4 Hz check (~0% CPU)
        if AppSettings.shared.isEnabled && AppSettings.shared.accumulateOnWindows {
            let mouseDragging = (NSEvent.pressedMouseButtons & 1) != 0 && !isShovelMode
            if mouseDragging {
                dragBoostRemaining = max(dragBoostRemaining, 0.25)
            } else if dragBoostRemaining > 0 {
                dragBoostRemaining = max(0, dragBoostRemaining - dt)
            }

            let pollInterval: Double = (dragBoostRemaining > 0) ? 0.0 : 0.25
            windowPollAccumulator += dt

            if windowPollAccumulator >= pollInterval {
                windowPollAccumulator = 0.0
                let ledges = WindowTracker.fetchVisibleLedges()
                var anyMoved = false
                for view in views {
                    if view.updateWindowLedges(ledges) {
                        anyMoved = true
                    }
                }
                if anyMoved {
                    dragBoostRemaining = 0.35
                }
            }

            // Switch seamlessly between 60 FPS (dragging) and 24/15 FPS (idle)
            let wantsBoost = dragBoostRemaining > 0
            if (wantsBoost && currentFPS < 55.0) || (!wantsBoost && currentFPS > 45.0) {
                updateAnimationState()
            }
        }

        for view in views {
            view.step(dt: dt)
        }
    }
}
