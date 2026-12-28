import AVFoundation
import CoreGraphics
import Vision

/// 앱 안에 복사해 둔 Live Photo의 영상 하나
final class Clip: @unchecked Sendable {
    let name: String
    let asset: AVURLAsset
    let track: AVAssetTrack
    let transform: CGAffineTransform
    /// 회전을 적용한 화면 크기
    let size: CGSize
    let frames: Int
    private let generator: AVAssetImageGenerator
    private let scrubber: AVAssetImageGenerator

    enum Problem: Error { case unreadable, tooShort }

    init(url: URL) async throws {
        name = url.lastPathComponent
        asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw Problem.unreadable }
        self.track = track
        let (natural, transform, range) = try await track.load(.naturalSize, .preferredTransform, .timeRange)
        self.transform = transform
        let box = CGRect(origin: .zero, size: natural).applying(transform)
        size = CGSize(width: abs(box.width), height: abs(box.height))
        guard size.width > 0, size.height > 0 else { throw Problem.unreadable }
        frames = Int((range.end.seconds * Double(fps)).rounded(.down))
        guard frames >= 20 else { throw Problem.tooShort }

        generator = Clip.exact(asset)
        scrubber = Clip.exact(asset)
        scrubber.maximumSize = CGSize(width: 1280, height: 1280)
    }

    private static func exact(_ asset: AVAsset) -> AVAssetImageGenerator {
        let g = AVAssetImageGenerator(asset: asset)
        g.appliesPreferredTrackTransform = true
        g.requestedTimeToleranceBefore = .zero
        g.requestedTimeToleranceAfter = .zero
        return g
    }

    /// 프레임의 한가운데 시각. 경계에 걸려 옆 프레임이 나오는 일을 막는다.
    static func time(_ frame: Int) -> CMTime { CMTime(value: CMTimeValue(frame * 20 + 10), timescale: 600) }

    /// 원본 해상도의 프레임. 멈춘 배경과 같은 프레임이다.
    func image(at frame: Int) async throws -> CGImage {
        try await generator.image(at: Clip.time(frame)).image
    }

    /// 손잡이를 끄는 동안 보여 줄 조금 작은 프레임. 끌다 취소되는 일이 재생과 저장에 쓰는 프레임을 건드리지 않게 따로 둔다.
    func glance(at frame: Int) async throws -> CGImage {
        try await scrubber.image(at: Clip.time(frame)).image
    }

    func thumbnails(_ count: Int) async -> [CGImage] {
        let g = AVAssetImageGenerator(asset: asset)
        g.appliesPreferredTrackTransform = true
        g.maximumSize = CGSize(width: 160, height: 240)
        let gap = CMTime(value: 100, timescale: 600)
        g.requestedTimeToleranceBefore = gap
        g.requestedTimeToleranceAfter = gap
        var out: [CGImage] = []
        for i in 0..<count {
            if let im = try? await g.image(at: Clip.time(i * (frames - 1) / max(count - 1, 1))).image { out.append(im) }
        }
        return out
    }

    /// 가장 큰 얼굴의 위치(왼쪽 위 원점, 0~1). 옆모습이나 가린 얼굴은 못 찾을 수 있어 시작값으로만 쓴다.
    static func face(in image: CGImage) async -> CGRect? {
        await Task.detached(priority: .userInitiated) {
            let request = VNDetectFaceRectanglesRequest()
            try? VNImageRequestHandler(cgImage: image).perform([request])
            guard let b = request.results?.max(by: { $0.boundingBox.width < $1.boundingBox.width })?.boundingBox else { return nil }
            return CGRect(x: b.minX, y: 1 - b.maxY, width: b.width, height: b.height)
        }.value
    }
}
