import AVFoundation
import Observation
import SwiftUI

/// 합성한 영상을 반복 재생한다.
@MainActor @Observable
final class FilmPlayer {
    private(set) var isPlaying = false
    private(set) var frame = 0
    private(set) var isReady = false
    @ObservationIgnored let player = AVPlayer()
    @ObservationIgnored private var clock: Any?
    @ObservationIgnored private var end: NSObjectProtocol?

    init() {
        player.isMuted = true
        player.actionAtItemEnd = .none
        player.preventsDisplaySleepDuringVideoPlayback = false
    }

    func load(_ item: AVPlayerItem) {
        if clock == nil {
            clock = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 15), queue: .main) { [weak self] t in
                MainActor.assumeIsolated { self?.frame = max(Int((t.seconds * Double(fps)).rounded(.down)), 0) }
            }
        }
        if let end { NotificationCenter.default.removeObserver(end) }
        end = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero) }
        }
        player.replaceCurrentItem(with: item)
        frame = 0
        isReady = true
    }

    func play() { player.play(); isPlaying = true }
    func pause() { player.pause(); isPlaying = false }
    func toggle() { isPlaying ? pause() : play() }
    func clear() { pause(); player.replaceCurrentItem(with: nil); isReady = false }

    func seek(to frame: Int) {
        player.seek(to: CMTime(value: CMTimeValue(frame), timescale: CMTimeScale(fps)), toleranceBefore: .zero, toleranceAfter: .zero)
        self.frame = frame
    }

    /// 화면을 떠날 때 부른다.
    func close() {
        clear()
        if let clock { player.removeTimeObserver(clock) }
        if let end { NotificationCenter.default.removeObserver(end) }
        clock = nil
        end = nil
    }
}

struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer
    final class Surface: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
    func makeUIView(context: Context) -> Surface {
        let v = Surface()
        v.playerLayer.player = player
        v.playerLayer.videoGravity = .resizeAspect
        v.isUserInteractionEnabled = false
        return v
    }
    func updateUIView(_ v: Surface, context: Context) { v.playerLayer.player = player }
}
