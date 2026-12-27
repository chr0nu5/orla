import AppKit
import Combine

@MainActor
final class Wallpaper: ObservableObject {
    private let defaults: UserDefaults
    private let desktop = Desktop()
    private var pending: Task<Void, Never>?
    private var loop: VideoLoop?
    private let lockScreen: LockScreen?
    private var lockJob: Task<Void, Never>?

    @Published private(set) var preferences: Preferences {
        didSet { preferences.save(to: defaults) }
    }
    @Published private(set) var poster: CGImage?
    @Published private(set) var state: PlaybackState = .paused
    @Published private(set) var loading = false
    @Published private(set) var error: String?

    @Published private(set) var lockEnabled: Bool
    @Published private(set) var preparingLock = false
    @Published private(set) var lockError: String?
    @Published var confirmLock = false

    init(defaults: UserDefaults = .standard, lockScreen: LockScreen? = nil) {
        self.lockScreen = lockScreen
        lockEnabled = lockScreen?.store.installed ?? false
        self.defaults = defaults
        preferences = .read(from: defaults)
        desktop.onConditionsChange = { [weak self] in self?.refreshPlayback() }
        desktop.onDisplaysChange = { [weak self] in self?.refreshDisplays() }
    }

    @discardableResult
    func restore() -> Task<Void, Never>? {
        guard let url = preferences.videoURL else { return nil }
        return load(url, restoring: true)
    }

    @discardableResult
    func load(_ url: URL, restoring: Bool = false) -> Task<Void, Never> {
        guard !preparingLock else { return Task {} }
        confirmLock = false
        lockError = nil
        pending?.cancel()
        loading = true
        error = nil
        let task = Task { [weak self] in
            do {
                let video = try await Video.load(url)
                guard !Task.isCancelled, let self else { return }
                if lockEnabled && !restoring {
                    guard await prepareLock(for: url) else {
                        self.error = lockError
                        loading = false
                        pending = nil
                        return
                    }
                }
                install(video, restoring: restoring)
            } catch {
                guard !Task.isCancelled, let self else { return }
                self.error = (error as? VideoError ?? .unreadable).localizedDescription
            }
            self?.loading = false
            self?.pending = nil
        }
        pending = task
        return task
    }

    private func install(_ video: Video, restoring: Bool) {
        stopPlayback()
        poster = video.poster
        preferences.videoURL = video.url
        if !restoring { preferences.paused = false }
        loop = VideoLoop(video: video) { [weak self] in
            self?.stopPlayback()
            self?.error = VideoError.playback.localizedDescription
        }
        refreshDisplays()
        refreshPlayback()
    }

    func togglePause() {
        preferences.paused.toggle()
        refreshPlayback()
    }

    var framing: Framing {
        get { preferences.framing }
        set {
            preferences.framing = newValue
            refreshDisplays()
        }
    }

    var allDisplays: Bool {
        get { preferences.allDisplays }
        set {
            preferences.allDisplays = newValue
            refreshDisplays()
        }
    }

    var pauseOnLowPower: Bool {
        get { preferences.pauseOnLowPower }
        set {
            preferences.pauseOnLowPower = newValue
            refreshPlayback()
        }
    }

    var pauseWhenHidden: Bool {
        get { preferences.pauseWhenHidden }
        set {
            preferences.pauseWhenHidden = newValue
            refreshPlayback()
        }
    }

    var canUseLockScreen: Bool { lockScreen?.available == true }

    var showOnLockScreen: Bool {
        get { lockEnabled || confirmLock || preparingLock }
        set {
            if newValue { confirmLock = true }
            else if confirmLock { confirmLock = false }
            else { disableLock() }
        }
    }

    func enableLock() {
        confirmLock = false
        guard !lockEnabled, !loading, !preparingLock, poster != nil,
              let url = preferences.videoURL else { return }
        lockJob = Task {
            _ = await prepareLock(for: url)
            lockJob = nil
        }
    }

    func cancelPreparation() {
        guard preparingLock else { return }
        lockJob?.cancel()
        pending?.cancel()
    }

    private func prepareLock(for url: URL) async -> Bool {
        guard let lockScreen else { return false }
        lockError = nil
        preparingLock = true
        defer {
            preparingLock = false
            lockEnabled = lockScreen.store.installed
        }
        do {
            try await lockScreen.apply(url)
            return true
        } catch is CancellationError {
            return false
        } catch {
            lockError = error.localizedDescription
            return false
        }
    }

    private func disableLock() {
        guard lockEnabled, !preparingLock, let lockScreen else { return }
        lockError = nil
        do {
            try lockScreen.restore()
            lockEnabled = false
            error = nil
        } catch {
            lockError = error.localizedDescription
        }
    }

    func remove() {
        guard !preparingLock else { return }
        disableLock()
        guard !lockEnabled else {
            error = lockError
            return
        }
        shutdown()
        preferences.videoURL = nil
        preferences.paused = false
        error = nil
    }

    func shutdown() {
        lockJob?.cancel()
        confirmLock = false
        pending?.cancel()
        pending = nil
        loading = false
        stopPlayback()
    }

    private func stopPlayback() {
        loop?.stop()
        loop = nil
        desktop.clear()
        poster = nil
        state = .paused
    }

    private func refreshDisplays() {
        guard let loop, let poster else { return }
        desktop.show(player: loop.player, poster: poster, preferences: preferences)
    }

    private func refreshPlayback() {
        guard let loop else { return }
        state = desktop.conditions.state(for: preferences)
        loop.setPlaying(state == .playing)
    }
}
