import AVFoundation
import CoreImage

/// 장면 하나를 그리는 데 필요한 값
final class ShotInstruction: NSObject, AVVideoCompositionInstructionProtocol, @unchecked Sendable {
    let timeRange: CMTimeRange
    let enablePostProcessing = false
    let containsTweening = true
    let requiredSourceTrackIDs: [NSValue]?
    let passthroughTrackID = kCMPersistentTrackID_Invalid

    let trackID: CMPersistentTrackID
    let transform: CGAffineTransform
    let pan: Double
    let overlay: CIImage
    let appears: CMTime
    /// '살짝 줄며 등장'을 켰을 때의 중심(0~1, 위가 원점)과 시작 배율
    let settle: (center: CGPoint, from: Double)?

    init(range: CMTimeRange, trackID: CMPersistentTrackID, transform: CGAffineTransform, shot: Shot, overlay: CGImage) {
        timeRange = range
        self.trackID = trackID
        requiredSourceTrackIDs = [NSNumber(value: trackID)]
        self.transform = transform
        pan = shot.pan
        self.overlay = CIImage(cgImage: overlay)
        appears = range.start + CMTime(value: CMTimeValue(shot.playing), timescale: CMTimeScale(fps))
        settle = shot.placement.settle ? (CGPoint(x: shot.printRect.midX, y: shot.printRect.midY), 1 / shot.placement.scale) : nil
    }

    /// 화면 크기 size에 맞춘 사진 층. 아직 뜨기 전이면 nil
    func layer(at time: CMTime, size: CGSize) -> CIImage? {
        guard time >= appears else { return nil }
        var image = overlay
        let fit = size.width / overlay.extent.width
        if fit != 1 { image = image.transformed(by: CGAffineTransform(scaleX: fit, y: fit)) }
        let f = (time - appears).seconds * Double(fps)
        if let settle, f < 6 {
            let u = 1 - pow(1 - f / 6, 3), k = settle.from + (1 - settle.from) * u
            let x = settle.center.x * size.width, y = (1 - settle.center.y) * size.height
            image = image.transformed(by: CGAffineTransform(translationX: -x, y: -y)
                .concatenating(CGAffineTransform(scaleX: k, y: k))
                .concatenating(CGAffineTransform(translationX: x, y: y)))
        }
        return image
    }
}

final class Compositor: NSObject, AVVideoCompositing, @unchecked Sendable {
    let sourcePixelBufferAttributes: [String: any Sendable]? = [kCVPixelBufferPixelFormatTypeKey as String: [kCVPixelFormatType_32BGRA]]
    let requiredPixelBufferAttributesForRenderContext: [String: any Sendable] = [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferMetalCompatibilityKey as String: true,
    ]
    private let queue = DispatchQueue(label: "still.compositor", qos: .userInitiated)
    /// 영상 쪽이 709로 읽을 때와 같은 색 공간. CGColorSpace.itur_709는 감마가 달라 저장본이 밝아진다.
    private let space: CGColorSpace = {
        let tags = [kCVImageBufferColorPrimariesKey: kCVImageBufferColorPrimaries_ITU_R_709_2,
                    kCVImageBufferTransferFunctionKey: kCVImageBufferTransferFunction_ITU_R_709_2,
                    kCVImageBufferYCbCrMatrixKey: kCVImageBufferYCbCrMatrix_ITU_R_709_2] as CFDictionary
        return CVImageBufferCreateColorSpaceFromAttachments(tags)?.takeRetainedValue() ?? CGColorSpace(name: CGColorSpace.itur_709)!
    }()

    enum Problem: Error { case noFrame }

    func renderContextChanged(_ newRenderContext: AVVideoCompositionRenderContext) {}

    func startRequest(_ request: AVAsynchronousVideoCompositionRequest) {
        queue.async { [space] in
            autoreleasepool {
                guard let step = request.videoCompositionInstruction as? ShotInstruction,
                      let source = request.sourceFrame(byTrackID: step.trackID),
                      let out = request.renderContext.newPixelBuffer() else {
                    request.finish(with: Problem.noFrame)
                    return
                }
                let size = CGSize(width: CVPixelBufferGetWidth(out), height: CVPixelBufferGetHeight(out))
                var image = Renderer.background(Renderer.upright(CIImage(cvPixelBuffer: source), step.transform), pan: step.pan, size: size)
                if let top = step.layer(at: request.compositionTime, size: size) { image = top.composited(over: image) }
                Renderer.context.render(image, to: out, bounds: CGRect(origin: .zero, size: size), colorSpace: space)
                request.finish(withComposedVideoFrame: out)
            }
        }
    }
}

/// 장면들을 이어 붙인 영상. 재생에도 저장에도 이것을 쓴다.
struct Film: @unchecked Sendable {
    let composition: AVComposition
    let video: AVVideoComposition
    let frames: Int

    enum Problem: Error { case empty, compose }

    static func make(_ shots: [Shot], clips: [String: Clip], size: CGSize = Renderer.canvas) async throws -> Film {
        guard !shots.isEmpty else { throw Problem.empty }
        let comp = AVMutableComposition()
        var steps: [ShotInstruction] = []
        var at = 0
        for shot in shots {
            try Task.checkCancellation()
            guard let clip = clips[shot.clip],
                  let track = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else { throw Problem.compose }
            let start = CMTime(value: CMTimeValue(at), timescale: CMTimeScale(fps))
            let moving = CMTime(value: CMTimeValue(shot.playing - 1), timescale: CMTimeScale(fps))
            let still = CMTime(value: CMTimeValue(shot.hold + 1), timescale: CMTimeScale(fps))
            // 움직이는 구간 뒤에, 마지막 프레임의 아주 짧은 조각을 길게 늘여 배경을 멈춘다.
            try track.insertTimeRange(CMTimeRange(start: Clip.time(shot.start), duration: moving), of: clip.track, at: start)
            let sliver = CMTime(value: 1, timescale: 600)
            try track.insertTimeRange(CMTimeRange(start: Clip.time(shot.end), duration: sliver), of: clip.track, at: start + moving)
            track.scaleTimeRange(CMTimeRange(start: start + moving, duration: sliver), toDuration: still)

            let capture = try await clip.image(at: shot.end)
            guard let overlay = await Task.detached(priority: .userInitiated, operation: { Renderer.overlay(shot, capture: capture) }).value else { throw Problem.compose }
            steps.append(ShotInstruction(range: CMTimeRange(start: start, duration: moving + still), trackID: track.trackID,
                                         transform: clip.transform, shot: shot, overlay: overlay))
            at += shot.total
        }
        let video = AVMutableVideoComposition()
        video.customVideoCompositorClass = Compositor.self
        video.renderSize = size
        video.frameDuration = CMTime(value: 1, timescale: CMTimeScale(fps))
        video.colorPrimaries = AVVideoColorPrimaries_ITU_R_709_2
        video.colorTransferFunction = AVVideoTransferFunction_ITU_R_709_2
        video.colorYCbCrMatrix = AVVideoYCbCrMatrix_ITU_R_709_2
        video.instructions = steps
        return Film(composition: comp, video: video, frames: at)
    }

    func playerItem() -> AVPlayerItem {
        let item = AVPlayerItem(asset: composition)
        item.videoComposition = video
        return item
    }
}
