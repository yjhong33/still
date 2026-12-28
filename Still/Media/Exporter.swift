import AVFoundation
import Photos

/// 1080×1920, 30fps, 소리 없는 H.264 MP4로 저장한다.
enum Exporter {
    enum Problem: Error { case noSpace, failed, noPermission }

    static func write(_ film: Film, to url: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        try? FileManager.default.removeItem(at: url)
        let need = Int64(film.frames) * 14_000_000 / 8 / Int64(fps) * 2
        if let free = try? url.deletingLastPathComponent().resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage,
           free > 0, free < need { throw Problem.noSpace }

        let reader = try AVAssetReader(asset: film.composition)
        let tracks = try await film.composition.loadTracks(withMediaType: .video)
        let output = AVAssetReaderVideoCompositionOutput(videoTracks: tracks, videoSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        output.videoComposition = film.video
        output.alwaysCopiesSampleData = false
        reader.add(output)

        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        writer.shouldOptimizeForNetworkUse = true
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(film.video.renderSize.width),
            AVVideoHeightKey: Int(film.video.renderSize.height),
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
            ],
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: 14_000_000,
                AVVideoExpectedSourceFrameRateKey: fps,
                AVVideoMaxKeyFrameIntervalKey: fps * 2,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
            ] as [String: Any],
        ])
        input.expectsMediaDataInRealTime = false
        writer.add(input)
        guard reader.startReading() else { throw reader.error ?? Problem.failed }
        guard writer.startWriting() else { throw writer.error ?? Problem.failed }
        writer.startSession(atSourceTime: .zero)

        do {
            var done = 0
            while true {
                try Task.checkCancellation()
                guard input.isReadyForMoreMediaData else {
                    if writer.status == .failed { throw writer.error ?? Problem.failed }
                    try await Task.sleep(for: .milliseconds(4))
                    continue
                }
                guard let sample = output.copyNextSampleBuffer() else { break }
                guard input.append(sample) else { throw writer.error ?? Problem.failed }
                done += 1
                if done % 5 == 0 { progress(min(Double(done) / Double(film.frames), 1)) }
            }
            guard reader.status == .completed else { throw reader.error ?? Problem.failed }
            input.markAsFinished()
            writer.endSession(atSourceTime: CMTime(value: CMTimeValue(film.frames), timescale: CMTimeScale(fps)))
            await writer.finishWriting()
            guard writer.status == .completed else { throw writer.error ?? Problem.failed }
            progress(1)
        } catch {
            reader.cancelReading()
            if writer.status == .writing { writer.cancelWriting() }
            try? FileManager.default.removeItem(at: url)
            if (error as NSError).domain == AVFoundationErrorDomain, (error as NSError).code == AVError.diskFull.rawValue { throw Problem.noSpace }
            throw error
        }
    }

    /// 사진 앱에 추가한다. 추가 권한만 묻는다.
    static func addToPhotos(_ url: URL) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { throw Problem.noPermission }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCreationRequest.forAsset().addResource(with: .video, fileURL: url, options: nil)
        }
    }
}
