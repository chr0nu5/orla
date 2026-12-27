import AppKit
import AVFoundation
import Testing

@testable import Orla

// Opt in on a Mac with a logged-in graphical session. These tests briefly show
// the fixtures behind the desktop icons and never touch the user's preferences.
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["ORLA_DESKTOP_TESTS"] == "1"))
@MainActor
struct DesktopTests {
    @Test func finderDrop() {
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        let target = VideoDropView(frame: .zero)
        var received: URL?
        target.received = { received = $0 }
        #expect(!target.acceptFiles(from: pasteboard))
        let url = fixture("portrait.mov").absoluteURL
        #expect(pasteboard.writeObjects([url as NSURL]))
        #expect(target.acceptFiles(from: pasteboard))
        #expect(received == url)
    }

    @Test func renderingAndCleanup() async throws {
        _ = NSApplication.shared
        let video = try await Video.load(fixture("loop.mp4"))
        let loop = VideoLoop(video: video) { Issue.record("Loop failed on desktop") }
        let desktop = Desktop()
        defer {
            desktop.clear()
            loop.stop()
        }
        let screen = try #require(NSScreen.screens.first)
        desktop.show(player: loop.player, poster: video.poster, preferences: Preferences())
        #expect(desktop.windows.count == NSScreen.screens.count)
        let window = try #require(desktop.windows[screen])
        #expect(window.frame == screen.frame)
        #expect(window.ignoresMouseEvents)
        #expect(!window.canBecomeKey)
        #expect(window.collectionBehavior.contains([.stationary, .canJoinAllSpaces, .ignoresCycle]))
        #expect(window.level.rawValue > CGWindowLevelForKey(.desktopWindow))
        #expect(window.level.rawValue < CGWindowLevelForKey(.desktopIconWindow))
        #expect(window.videoLayer.videoGravity == .resizeAspectFill)

        // Exercise sharing an actual player even on a machine with one display.
        let extra = WallpaperWindow(screen: screen, player: loop.player, poster: video.poster)
        extra.update(frame: CGRect(x: 0, y: 0, width: 128, height: 128), framing: .fill)
        extra.orderFrontRegardless()
        defer { extra.dismiss() }
        loop.setPlaying(true)
        for _ in 0..<50 {
            if extra.videoLayer.isReadyForDisplay && window.videoLayer.isReadyForDisplay { break }
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(window.videoLayer.isReadyForDisplay)
        #expect(extra.videoLayer.isReadyForDisplay)
        #expect(window.videoLayer.frame.size == screen.frame.size)
        desktop.show(player: loop.player, poster: video.poster,
                     preferences: Preferences(framing: .fit, allDisplays: false))
        #expect(desktop.windows.count == 1)
        #expect(window.videoLayer.videoGravity == .resizeAspect)
        #expect(desktop.windows[screen] === window)
        desktop.clear()
        #expect(!window.isVisible)
        #expect(window.videoLayer.player == nil)
        #expect(desktop.windows.isEmpty)
    }

    @Test func replacementFailureAndCancellation() async throws {
        _ = NSApplication.shared
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        let wallpaper = Wallpaper(defaults: defaults)
        defer {
            wallpaper.shutdown()
            defaults.removePersistentDomain(forName: suite)
        }
        let first = wallpaper.load(fixture("portrait.mov"))
        let second = wallpaper.load(fixture("loop.m4v"))
        await first.value
        await second.value
        #expect(wallpaper.error == nil)
        #expect(wallpaper.preferences.videoURL == fixture("loop.m4v").absoluteURL)
        #expect(wallpaper.poster != nil)
        wallpaper.togglePause()
        #expect(wallpaper.state == .paused)
        wallpaper.framing = .fit
        wallpaper.allDisplays = false
        wallpaper.pauseWhenHidden = false
        wallpaper.pauseOnLowPower = false
        #expect(wallpaper.state == .paused)
        await wallpaper.load(fixture("sound.mp4")).value
        #expect(wallpaper.error != nil)
        #expect(wallpaper.poster != nil)
        #expect(wallpaper.preferences.videoURL == fixture("loop.m4v").absoluteURL)
        #expect(wallpaper.preferences.paused)
        #expect(Preferences.read(from: defaults) == wallpaper.preferences)
        wallpaper.shutdown()
        let restarted = Wallpaper(defaults: defaults)
        defer { restarted.shutdown() }
        await restarted.restore()?.value
        #expect(restarted.poster != nil)
        #expect(restarted.state == .paused)
        #expect(restarted.framing == .fit)
        #expect(!restarted.allDisplays)
        #expect(!restarted.pauseWhenHidden)
        #expect(!restarted.pauseOnLowPower)
        #expect(restarted.preferences.videoURL == wallpaper.preferences.videoURL)
        let pending = wallpaper.load(fixture("loop.mp4"))
        wallpaper.remove()
        await pending.value
        #expect(wallpaper.poster == nil)
        #expect(wallpaper.preferences.videoURL == nil)
        #expect(!wallpaper.loading)
        #expect(wallpaper.error == nil)
    }
}
