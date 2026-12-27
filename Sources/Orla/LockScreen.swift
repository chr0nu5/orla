import AppKit

/// Only the app creates a live store. Tests inject a temporary directory and a stub reload.
struct LockScreen: Sendable {
    let store: AerialStore
    var available = true

    static var system: LockScreen {
        let base = URL.applicationSupportDirectory
        return LockScreen(store: AerialStore(
            root: base.appending(path: "com.apple.wallpaper"),
            folder: base.appending(path: "Orla/LockScreen"),
            reload: {
                let task = Process()
                task.executableURL = URL(fileURLWithPath: "/bin/launchctl")
                task.arguments = ["kickstart", "-k", "gui/\(getuid())/com.apple.wallpaper.agent"]
                try task.run()
                task.waitUntilExit()
                guard task.terminationStatus == 0 else { throw LockScreenError.refresh }
            }
        ), available: ProcessInfo.processInfo.operatingSystemVersion.majorVersion == 26)
    }

    private func checkSettings() throws {
        // The Wallpaper pane keeps an in-memory index and can undo the edit on close.
        if !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.systempreferences").isEmpty {
            throw LockScreenError.settingsOpen
        }
    }

    @MainActor
    func apply(_ url: URL) async throws {
        guard available else { throw LockScreenError.unsupported }
        try checkSettings()
        let temp = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".mov")
        defer { try? FileManager.default.removeItem(at: temp) }
        let png = try await LockScreenMovie.prepare(url, at: temp)
        try Task.checkCancellation()
        try checkSettings()
        try store.install(movie: temp, png: png)
    }

    func restore() throws {
        try checkSettings()
        try store.restore()
    }
}
