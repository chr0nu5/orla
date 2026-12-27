import AVFoundation
import CoreGraphics
import Foundation
import UniformTypeIdentifiers

enum VideoError: LocalizedError {
    case unsupported, missing, unreadable, noVideo, playback

    var errorDescription: String? {
        switch self {
        case .unsupported: "Choose a local MOV, MP4, or M4V file."
        case .missing: "File unavailable. Choose the video again."
        case .unreadable: "Couldn’t open this video. Try an H.264 or HEVC file."
        case .noVideo: "This file has no playable video track."
        case .playback: "Playback stopped. Choose the video again."
        }
    }
}

struct Video {
    static let extensions = ["mov", "mp4", "m4v"]
    static var types: [UTType] { extensions.compactMap { UTType(filenameExtension: $0) } }

    let url: URL
    let asset: AVComposition
    let poster: CGImage

    static func accepts(_ url: URL) -> Bool {
        url.isFileURL && extensions.contains(url.pathExtension.lowercased())
    }

    static func load(_ url: URL) async throws -> sending Video {
        try Task.checkCancellation()
        guard accepts(url) else { throw VideoError.unsupported }
        guard (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
              FileManager.default.isReadableFile(atPath: url.path)
        else { throw VideoError.missing }

        let source = AVURLAsset(url: url)
        let (playable, protected) = try await source.load(.isPlayable, .hasProtectedContent)
        guard playable && !protected else { throw VideoError.unreadable }
        guard let track = try await source.loadTracks(withMediaType: .video).first else {
            throw VideoError.noVideo
        }
        let (range, transform, decodable) = try await track.load(.timeRange, .preferredTransform, .isDecodable)
        guard decodable, range.isValid, range.duration.isNumeric, range.duration > .zero else {
            throw VideoError.noVideo
        }
        try Task.checkCancellation()

        // Reference just the video samples. No audio decoding, file copy or transcoding.
        let composition = AVMutableComposition()
        guard let output = composition.addMutableTrack(
            withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid
        ) else { throw VideoError.noVideo }
        try output.insertTimeRange(range, of: track, at: .zero)
        output.preferredTransform = transform

        guard let asset = composition.copy() as? AVComposition else { throw VideoError.unreadable }
        let duration = try await asset.load(.duration)
        guard duration.isNumeric, duration > .zero else { throw VideoError.noVideo }
        try Task.checkCancellation()

        // Decode one frame before replacing a working wallpaper.
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 720, height: 720)
        let poster = try await generator.image(at: .zero).image
        return Video(url: url.absoluteURL, asset: asset, poster: poster)
    }
}

@MainActor
final class VideoLoop {
    let player = AVQueuePlayer()
    let looper: AVPlayerLooper
    private var observation: NSKeyValueObservation?

    init(video: Video, onFailure: @escaping @MainActor () -> Void) {
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        player.allowsExternalPlayback = false
        looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(asset: video.asset))
        observation = looper.observe(\.status, options: [.initial, .new]) { [weak self] looper, _ in
            guard looper.status == .failed else { return }
            Task { @MainActor in
                guard self?.observation != nil else { return }
                onFailure()
            }
        }
    }

    func setPlaying(_ playing: Bool) {
        if playing { player.play() } else { player.pause() }
    }

    func stop() {
        observation = nil
        player.pause()
        looper.disableLooping()
        player.removeAllItems()
    }
}
