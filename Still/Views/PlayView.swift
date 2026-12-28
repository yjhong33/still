import SwiftUI

/// 저장하기 전에 전체를 보고, 저장하거나 공유한다.
struct PlayView: View {
    enum Goal { case photos, share }
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var player = FilmPlayer()
    @State private var film: Film?
    @State private var failed = false
    @State private var saving: Goal?

    var body: some View {
        let now = Timeline.locate(player.frame, in: model.shots)
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack(spacing: 4) {
                    ForEach(Array(model.shots.enumerated()), id: \.element.id) { i, s in
                        let part = i < now.index ? 1 : i > now.index ? 0 : Double(now.frame) / Double(s.total)
                        Button { player.seek(to: Timeline.start(of: i, in: model.shots)) } label: {
                            Capsule().fill(.white.opacity(0.3)).overlay(alignment: .leading) { GeometryReader { g in Capsule().fill(Theme.film).frame(width: g.size.width * part) } }
                                .frame(height: 4).frame(minHeight: 28).contentShape(.rect)
                        }
                        .buttonStyle(.plain).accessibilityLabel(tr("{0}번째 장면으로", i + 1))
                    }
                }
                .padding(.horizontal, 16)
                HStack {
                    IconButton("chevron.left", tr("편집으로")) { model.screen = .edit }
                    Spacer()
                    VStack(spacing: 0) {
                        Text(tr("미리보기")).font(.headline).accessibilityAddTraits(.isHeader)
                        Text("\(now.index + 1) / \(model.shots.count)").font(.footnote).monospacedDigit()
                    }
                    Spacer()
                    IconButton(player.isPlaying ? "pause" : "play", player.isPlaying ? tr("멈춤") : tr("재생")) { player.toggle() }
                }
                .padding(.horizontal, 4)
                // 저장될 화면 전체를 가리지 않고 보여 준다.
                PlayerLayerView(player: player.player).aspectRatio(9 / 16, contentMode: .fit)
                    .clipShape(.rect(cornerRadius: 12))
                    .overlay { if film == nil && !failed { ProgressView().tint(Theme.ink) } }
                    .onTapGesture { player.toggle() }
                    .accessibilityElement().accessibilityLabel(tr("전체 이어보기")).accessibilityAddTraits(.isButton).accessibilityAction { player.toggle() }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.vertical, 8)
                if failed {
                    Text(tr("이어 붙이지 못했어요")).font(.headline).padding(.bottom, 12)
                    Button(tr("다시 해보기")) { Task { await build() } }.buttonStyle(MainButton()).padding(.horizontal, 16)
                } else {
                    VStack(spacing: 0) {
                        // 준비가 덜 됐어도 누를 수 있다. 준비되는 대로 저장이 이어진다.
                        Button(tr("저장하기")) { player.pause(); saving = .photos }.buttonStyle(MainButton())
                        Button(tr("공유하기")) { player.pause(); saving = .share }.buttonStyle(QuietButton(color: Theme.ink))
                    }
                    .padding(.horizontal, 16)
                }
            }
            if let saving { SaveSheet(film: film, goal: saving) { self.saving = nil } }
        }
        .task { await build() }
        .onChange(of: player.failed) { _, broken in if broken && saving == nil { film = nil; failed = true } }
        .onDisappear { player.close() }
    }

    private func build() async {
        failed = false
        do {
            let made = try await Film.make(model.shots, clips: model.clips)
            film = made
            player.load(made.playerItem())
            if !calm && saving == nil { player.play() }
        } catch { if !Task.isCancelled { failed = true; saving = nil } }
    }
}

struct SaveSheet: View {
    enum Phase: Equatable { case working, done(inPhotos: Bool), noPermission, noSpace, failed }
    @Environment(\.openURL) private var openURL
    @Environment(AppModel.self) private var model
    /// 이어 붙이는 중이면 nil
    let film: Film?
    let goal: PlayView.Goal
    let close: () -> Void
    @State private var phase = Phase.working
    @State private var progress = 0.0
    @State private var attempt = 0
    /// 저장할 때마다 다른 자리에 만든다. 취소한 작업의 뒷정리가 새 파일을 지우지 않는다.
    @State private var url = SaveSheet.folder.appending(path: UUID().uuidString).appending(path: "Still.mp4")
    static let folder = URL.temporaryDirectory.appending(path: "exports")
    private struct Turn: Equatable { let attempt: Int, ready: Bool }

    var body: some View {
        BottomSheet {
            switch phase {
            case .working:
                Text(tr("영상을 만들고 있어요")).font(.headline)
                ProgressView(value: progress).tint(Theme.film)
                Button(tr("취소")) { close() }.buttonStyle(QuietButton())
            case .done(let inPhotos):
                Text(inPhotos ? tr("사진 앱에 저장했어요") : tr("영상을 만들었어요")).font(.headline)
                Text("\(seconds(film?.frames ?? 0)), 1080×1920").font(.subheadline).foregroundStyle(Theme.soft)
                ShareLink(item: url) { Text(tr("공유하기")) }.buttonStyle(MainButton())
                Button(tr("닫기")) { close() }.buttonStyle(QuietButton())
            case .noPermission:
                Text(tr("영상은 만들었지만 사진 앱에 넣지 못했어요")).font(.headline)
                Text(tr("설정에서 사진 추가를 허용하거나, 공유하기에서 저장할 곳을 골라 주세요.")).font(.subheadline).foregroundStyle(Theme.soft)
                ShareLink(item: url) { Text(tr("공유하기")) }.buttonStyle(MainButton())
                Button(tr("설정 열기")) { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }.buttonStyle(QuietButton())
                Button(tr("닫기")) { close() }.buttonStyle(QuietButton())
            case .noSpace, .failed:
                Text(phase == .noSpace ? tr("저장 공간이 모자라요") : tr("영상을 만들지 못했어요")).font(.headline)
                Text(phase == .noSpace ? tr("편집은 그대로 있어요. 공간을 비우고 다시 저장해 주세요.") : tr("편집은 그대로 있어요. 만드는 동안 앱을 켜 두고 다시 해 주세요.")).font(.subheadline).foregroundStyle(Theme.soft)
                Button(tr("다시 저장")) { attempt += 1 }.buttonStyle(MainButton())
                Button(tr("닫기")) { close() }.buttonStyle(QuietButton())
            }
        }
        // 창이 닫히면 작업도 취소되고, 만들던 파일은 지워진다.
        .task(id: Turn(attempt: attempt, ready: film != nil)) { await save() }
    }

    private func save() async {
        guard let film else { return }
        phase = .working
        progress = 0
        UIApplication.shared.isIdleTimerDisabled = true
        defer { UIApplication.shared.isIdleTimerDisabled = false }
        do {
            let url = url
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let work = Task.detached(priority: .userInitiated) { try await Exporter.write(film, to: url) { p in Task { @MainActor in progress = p } } }
            try await withTaskCancellationHandler { try await work.value } onCancel: { work.cancel() }
            guard goal == .photos else { return phase = .done(inPhotos: false) }
            do {
                try await Exporter.addToPhotos(url)
                model.markExported()
                phase = .done(inPhotos: true)
            } catch Exporter.Problem.noPermission { phase = .noPermission } catch { phase = .done(inPhotos: false) }
        } catch Exporter.Problem.noSpace { phase = .noSpace } catch { if !Task.isCancelled { phase = .failed } }
    }
}
