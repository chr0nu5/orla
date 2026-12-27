import AppKit
import AVFoundation

/// One passive window per display. The Finder keeps all clicks and desktop icons.
@MainActor
final class WallpaperWindow: NSWindow {
    let videoLayer = AVPlayerLayer()

    init(screen: NSScreen, player: AVPlayer, poster: CGImage) {
        super.init(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        level = .init(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        ignoresMouseEvents = true
        canHide = false
        isExcludedFromWindowsMenu = true
        hasShadow = false
        backgroundColor = .black
        animationBehavior = .none

        // Keep the poster visible until the first frame arrives, even when starting paused.
        let backing = CALayer()
        backing.frame = CGRect(origin: .zero, size: screen.frame.size)
        backing.contents = poster
        backing.masksToBounds = true
        videoLayer.frame = backing.bounds
        videoLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        videoLayer.player = player
        backing.addSublayer(videoLayer)
        contentView?.layer = backing
        contentView?.wantsLayer = true
    }

    func update(frame: CGRect, framing: Framing) {
        if self.frame != frame { setFrame(frame, display: true) }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        videoLayer.videoGravity = framing == .fill ? .resizeAspectFill : .resizeAspect
        contentView?.layer?.contentsGravity = framing == .fill ? .resizeAspectFill : .resizeAspect
        CATransaction.commit()
    }

    func dismiss() {
        delegate = nil
        videoLayer.player = nil
        orderOut(nil)
        close()
    }
}

@MainActor
final class Desktop: NSObject, NSWindowDelegate {
    private(set) var windows: [NSScreen: WallpaperWindow] = [:]
    private(set) var conditions = PlaybackConditions(lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled)
    var onConditionsChange: (() -> Void)?
    var onDisplaysChange: (() -> Void)?

    override init() {
        super.init()
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.sessionDidBecomeActiveNotification, NSWorkspace.sessionDidResignActiveNotification] {
            workspace.addObserver(self, selector: #selector(workspaceChanged), name: name, object: nil)
        }
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(powerChanged),
                           name: .NSProcessInfoPowerStateDidChange, object: nil)
        center.addObserver(self, selector: #selector(displaysChanged),
                           name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    func show(player: AVPlayer, poster: CGImage, preferences: Preferences) {
        let screens = NSScreen.screens
        let targets = preferences.allDisplays ? screens : Array(screens.prefix(1))
        for (screen, window) in windows where !targets.contains(screen) {
            windows.removeValue(forKey: screen)
            window.dismiss()
        }
        for screen in targets {
            if let window = windows[screen] {
                window.update(frame: screen.frame, framing: preferences.framing)
            } else {
                let window = WallpaperWindow(screen: screen, player: player, poster: poster)
                window.update(frame: screen.frame, framing: preferences.framing)
                windows[screen] = window
                window.delegate = self
                window.orderFrontRegardless()
            }
        }
        updateVisibility()
    }

    func clear() {
        for window in windows.values { window.dismiss() }
        windows.removeAll()
    }

    func windowDidChangeOcclusionState(_ notification: Notification) {
        updateVisibility()
    }

    private func updateVisibility() {
        let visible = windows.values.contains { $0.occlusionState.contains(.visible) }
        guard conditions.visible != visible else { return }
        conditions.visible = visible
        onConditionsChange?()
    }

    @objc private func displaysChanged() {
        onDisplaysChange?()
    }

    @objc private nonisolated func powerChanged() {
        Task { @MainActor in
            conditions.lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            onConditionsChange?()
        }
    }

    @objc private func workspaceChanged(_ notification: Notification) {
        switch notification.name {
        case NSWorkspace.screensDidSleepNotification: conditions.screensAsleep = true
        case NSWorkspace.screensDidWakeNotification: conditions.screensAsleep = false
        case NSWorkspace.sessionDidResignActiveNotification: conditions.sessionInactive = true
        case NSWorkspace.sessionDidBecomeActiveNotification: conditions.sessionInactive = false
        default: return
        }
        onConditionsChange?()
    }
}
