import AVFoundation
import ImageIO
import UniformTypeIdentifiers
import VideoToolbox

enum LockScreenMovie {
    /// Tahoe's aerial renderer expects an easily seekable HEVC movie. It plays
    /// through a clip once, so repeat short videos for the first minute of a lock.
    static func prepare(_ url: URL, at destination: URL, minimumSeconds: Double = 60) async throws -> Data {
        let video = try await Video.load(url)
        guard let track = try await video.asset.loadTracks(withMediaType: .video).first else {
            throw VideoError.noVideo
        }
        let (size, transform, range) = try await track.load(.naturalSize, .preferredTransform, .timeRange)
        let timeline = AVMutableComposition()
        guard let picture = timeline.addMutableTrack(
            withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid
        ) else { throw LockScreenError.conversion }
        var cursor = CMTime.zero
        for _ in 0..<120 {
            try picture.insertTimeRange(range, of: track, at: cursor)
            cursor = cursor + range.duration
            if cursor.seconds >= minimumSeconds { break }
        }

        let reader = try AVAssetReader(asset: timeline)
        let output = AVAssetReaderTrackOutput(track: picture, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange
        ])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw LockScreenError.conversion }
        reader.add(output)

        // The unlock transition progressively drops frames from higher temporal
        // layers. A plain HEVC movie can play once but fail on the next unlock.
        let fps = max(1, try await track.load(.nominalFrameRate))
        let compression: [String: Any] = [
            AVVideoExpectedSourceFrameRateKey: fps,
            kVTCompressionPropertyKey_BaseLayerFrameRate as String: fps / 2,
            AVVideoProfileLevelKey: kVTProfileLevel_HEVC_Main10_AutoLevel,
            AVVideoAverageBitRateKey: max(1_000_000, min(24_000_000, Int(size.width * size.height * 4))),
            AVVideoMaxKeyFrameIntervalKey: 12,
            AVVideoAllowFrameReorderingKey: false
        ]
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: Int(size.width), AVVideoHeightKey: Int(size.height),
            AVVideoCompressionPropertiesKey: compression
        ]
        let writer = try AVAssetWriter(outputURL: destination, fileType: .mov)
        guard writer.canApply(outputSettings: settings, forMediaType: .video) else {
            throw LockScreenError.conversion
        }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.transform = transform
        guard writer.canAdd(input) else { throw LockScreenError.conversion }
        writer.add(input)
        guard reader.startReading(), writer.startWriting() else { throw LockScreenError.conversion }
        writer.startSession(atSourceTime: .zero)
        defer {
            if reader.status == .reading { reader.cancelReading() }
            if writer.status == .writing { writer.cancelWriting() }
        }
        while reader.status == .reading {
            try Task.checkCancellation()
            guard writer.status == .writing else { throw LockScreenError.conversion }
            guard input.isReadyForMoreMediaData else {
                try await Task.sleep(for: .milliseconds(5))
                continue
            }
            guard let sample = output.copyNextSampleBuffer() else { break }
            guard input.append(sample) else { throw LockScreenError.conversion }
        }
        guard reader.status == .completed else { throw LockScreenError.conversion }
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw LockScreenError.conversion }
        try Task.checkCancellation()
        // Check both HEVC sample groups before changing the user's wallpaper.
        let movie = try Data(contentsOf: destination, options: .mappedIfSafe)
        guard movie.range(of: Data("tscl".utf8), options: .backwards) != nil,
              movie.range(of: Data("tsas".utf8), options: .backwards) != nil else {
            throw LockScreenError.noTemporalLayers
        }
        _ = try await Video.load(destination)

        let png = NSMutableData()
        guard let image = CGImageDestinationCreateWithData(png, UTType.png.identifier as CFString, 1, nil)
        else { throw LockScreenError.conversion }
        CGImageDestinationAddImage(image, video.poster, nil)
        guard CGImageDestinationFinalize(image) else { throw LockScreenError.conversion }
        return png as Data
    }
}
