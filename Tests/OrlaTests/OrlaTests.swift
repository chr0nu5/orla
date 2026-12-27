import AVFoundation
import Foundation
import Testing

@testable import Orla

func fixture(_ name: String) -> URL {
    Bundle.module.resourceURL!.appending(path: "Fixtures").appending(path: name)
}

struct PlaybackTests {
    @Test func manualPauseSurvivesAutomaticChanges() {
        let prefs = Preferences(paused: true)
        var conditions = PlaybackConditions(screensAsleep: true, sessionInactive: true, lowPower: true, visible: false)
        #expect(conditions.state(for: prefs) == .paused)
        conditions = PlaybackConditions()
        #expect(conditions.state(for: prefs) == .paused)
    }

    @Test func independentReasonsToPause() {
        let prefs = Preferences()
        var conditions = PlaybackConditions()
        #expect(conditions.state(for: prefs) == .playing)
        conditions.screensAsleep = true
        conditions.sessionInactive = true
        #expect(conditions.state(for: prefs) == .asleep)
        conditions.screensAsleep = false
        #expect(conditions.state(for: prefs) == .asleep)
        conditions.sessionInactive = false
        conditions.lowPower = true
        #expect(conditions.state(for: prefs) == .lowPower)
        #expect(conditions.state(for: Preferences(pauseOnLowPower: false)) == .playing)
        conditions.visible = false
        conditions.lowPower = false
        #expect(conditions.state(for: prefs) == .hidden)
        #expect(conditions.state(for: Preferences(pauseWhenHidden: false)) == .playing)
        conditions.visible = true
        #expect(conditions.state(for: prefs) == .playing)
    }

    @Test func restoreOlderPreferences() throws {
        let data = Data(#"{"videoURL":"file:///tmp/clip.mov","paused":true}"#.utf8)
        let prefs = try JSONDecoder().decode(Preferences.self, from: data)
        #expect(prefs.videoURL?.lastPathComponent == "clip.mov")
        #expect(prefs.paused)
        #expect(prefs.pauseWhenHidden)
    }

    @Test func persistSettingsAndSelection() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(Preferences.read(from: defaults) == Preferences())
        let preferences = Preferences(videoURL: URL(fileURLWithPath: "/tmp/Café ①.mp4"), paused: true,
                                      framing: .fit, allDisplays: false, pauseOnLowPower: false)
        preferences.save(to: defaults)
        #expect(Preferences.read(from: defaults) == preferences)
    }
}

struct VideoTests {
    @Test(arguments: ["x.MOV", "a.b.Mp4", "café .m4V"])
    func localVideo(_ name: String) {
        #expect(Video.accepts(URL(fileURLWithPath: name)))
    }

    @Test func onlyLocalAndSupportedFiles() {
        #expect(!Video.accepts(URL(string: "https://example.org/remote.mp4")!))
        #expect(!Video.accepts(URL(fileURLWithPath: "a.mp4.exe")))
        #expect(!Video.accepts(URL(fileURLWithPath: "movie.avi")))
        #expect(!Video.accepts(URL(fileURLWithPath: "no-extension")))
        #expect(Video.types.count == 3)
    }

    @Test(arguments: ["loop.mp4", "loop.m4v", "portrait.mov"])
    func prepareVideo(_ name: String) async throws {
        let video = try await Video.load(fixture(name))
        let duration = try await video.asset.load(.duration)
        let tracks = try await video.asset.load(.tracks)
        #expect(duration.seconds > 0)
        #expect(tracks.count == 1)
        #expect(tracks.first?.mediaType == .video)
        #expect((video.poster.height > video.poster.width) == (name == "portrait.mov"))
    }

    @Test func noVideoTrack() async {
        await #expect(throws: VideoError.noVideo) { _ = try await Video.load(fixture("sound.mp4")) }
    }

    @Test func missingVideo() async {
        await #expect(throws: VideoError.missing) { _ = try await Video.load(fixture("missing.mov")) }
    }

    @Test func corruptedFile() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".mp4")
        try Data([0xFF, 0x01, 0x02]).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        await #expect(throws: (any Error).self) { _ = try await Video.load(url) }
    }

    @Test @MainActor func loopAndPause() async throws {
        let video = try await Video.load(fixture("loop.mp4"))
        let loop = VideoLoop(video: video) { Issue.record("Loop failed") }
        defer { loop.stop() }
        #expect(loop.player.isMuted)
        #expect(!loop.player.preventsDisplaySleepDuringVideoPlayback)
        #expect(!loop.player.allowsExternalPlayback)
        loop.setPlaying(true)
        for _ in 0..<60 where loop.looper.loopCount == 0 {
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(loop.looper.loopCount > 0)
        loop.setPlaying(false)
        #expect(loop.player.rate == 0)
        loop.stop()
        #expect(loop.player.items().isEmpty)
    }
}
