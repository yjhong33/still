import AVFoundation
import Observation
import SwiftUI

/// 합성한 영상을 반복 재생한다.
@MainActor @Observable
final class FilmPlayer {
    private(set) var isPlaying = false
    private(set) var frame = 0
    private(set) var isReady = false
    private(set) var failed = false
    @ObservationIgnored let player = AVPlayer()
    @ObservationIgnored private var clock: Any?
    @ObservationIgnored private var notes: [NSObjectProtocol] = []
    @ObservationIgnored private var watch: NSKeyValueObservation?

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
        forget()
        failed = false
        on(AVPlayerItem.didPlayToEndTimeNotification, item) { me in
            me.player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero) { [weak me] _ in Task { @MainActor in me?.resume() } }
        }
        // 전화, 화면 잠금, 다른 앱에 다녀오면 시스템이 재생을 세워 둔다. 재생 중이었다면 이어서 튼다.
        on(AVPlayerItem.playbackStalledNotification, item) { $0.resume() }
        on(UIApplication.didBecomeActiveNotification, nil) { $0.resume() }
        on(AVPlayerItem.failedToPlayToEndTimeNotification, item) { $0.fail() }
        watch = item.observe(\.status) { [weak self] item, _ in
            guard item.status == .failed else { return }
            Task { @MainActor in if self?.player.currentItem === item { self?.fail() } }
        }
        player.replaceCurrentItem(with: item)
        frame = 0
        isReady = true
    }

    private func on(_ name: Notification.Name, _ object: Any?, _ act: @escaping @MainActor (FilmPlayer) -> Void) {
        notes.append(NotificationCenter.default.addObserver(forName: name, object: object, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if let self { act(self) } }
        })
    }
    private func forget() {
        notes.forEach { NotificationCenter.default.removeObserver($0) }
        notes = []
        watch = nil
    }
    private func resume() { if isPlaying && player.rate == 0 { player.play() } }
    private func fail() { pause(); failed = true }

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
        clock = nil
        forget()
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
