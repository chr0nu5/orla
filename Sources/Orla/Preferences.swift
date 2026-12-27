import Foundation

enum Framing: String, Codable {
    case fill
    case fit
}

struct Preferences: Codable, Equatable {
    var videoURL: URL?
    var paused = false
    var framing: Framing = .fill
    var allDisplays = true
    var pauseOnLowPower = true
    var pauseWhenHidden = true

    private static let key = "wallpaper.v1"

    static func read(from defaults: UserDefaults) -> Self {
        guard let data = defaults.data(forKey: key),
              let saved = try? JSONDecoder().decode(Self.self, from: data)
        else { return Self() }
        return saved
    }

    func save(to defaults: UserDefaults) {
        defaults.set(try? JSONEncoder().encode(self), forKey: Self.key)
    }
}

// Keep the user's selection when a newer version adds a preference.
extension Preferences {
    init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        videoURL = try values.decodeIfPresent(URL.self, forKey: .videoURL)
        paused = try values.decodeIfPresent(Bool.self, forKey: .paused) ?? paused
        framing = try values.decodeIfPresent(Framing.self, forKey: .framing) ?? framing
        allDisplays = try values.decodeIfPresent(Bool.self, forKey: .allDisplays) ?? allDisplays
        pauseOnLowPower = try values.decodeIfPresent(Bool.self, forKey: .pauseOnLowPower) ?? pauseOnLowPower
        pauseWhenHidden = try values.decodeIfPresent(Bool.self, forKey: .pauseWhenHidden) ?? pauseWhenHidden
    }
}

enum PlaybackState: Equatable {
    case playing
    case paused
    case lowPower
    case hidden
    case asleep
}

struct PlaybackConditions {
    var screensAsleep = false
    var sessionInactive = false
    var lowPower = false
    var visible = true

    func state(for preferences: Preferences) -> PlaybackState {
        if preferences.paused { return .paused }
        if screensAsleep || sessionInactive { return .asleep }
        if preferences.pauseOnLowPower && lowPower { return .lowPower }
        if preferences.pauseWhenHidden && !visible { return .hidden }
        return .playing
    }
}
