import SwiftUI

struct PlayView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var player = FilmPlayer()
    @State private var film: Film?
    @State private var failed = false
    @State private var isSaving = false

    var body: some View {
        let now = Timeline.locate(player.frame, in: model.shots)
        ZStack {
            Color.black.ignoresSafeArea()
            PlayerLayerView(player: player.player).aspectRatio(9 / 16, contentMode: .fit)
                .overlay { if film == nil && !failed { ProgressView().tint(Theme.ink) } }
                .onTapGesture { player.toggle() }
                .accessibilityElement().accessibilityLabel("전체 이어보기").accessibilityAddTraits(.isButton).accessibilityAction { player.toggle() }
            VStack(spacing: 0) {
                HStack(spacing: 4) {
                    ForEach(Array(model.shots.enumerated()), id: \.element.id) { i, s in
                        let part = i < now.index ? 1 : i > now.index ? 0 : Double(now.frame) / Double(s.total)
                        Button { player.seek(to: Timeline.start(of: i, in: model.shots)) } label: {
                            Capsule().fill(.white.opacity(0.3)).overlay(alignment: .leading) { GeometryReader { g in Capsule().fill(Theme.film).frame(width: g.size.width * part) } }
                                .frame(height: 4).frame(minHeight: 28).contentShape(.rect)
                        }
                        .buttonStyle(.plain).accessibilityLabel("\(i + 1)번째 장면으로")
                    }
                }
                .padding(.horizontal, 16)
                HStack {
                    IconButton("chevron.left", "편집으로") { model.screen = .edit }
                    Spacer()
                    Text("\(now.index + 1) / \(model.shots.count)").font(.subheadline).monospacedDigit()
                    Spacer()
                    IconButton(player.isPlaying ? "pause" : "play", player.isPlaying ? "멈춤" : "재생") { player.toggle() }
                }
                .padding(.horizontal, 4)
                .background(LinearGradient(colors: [.black.opacity(0.5), .clear], startPoint: .top, endPoint: .bottom).padding(.top, -90).ignoresSafeArea())
                Spacer()
                if failed {
                    Text("이어 붙이지 못했어요").font(.headline).padding(.bottom, 12)
                    Button("다시 해보기") { Task { await build() } }.buttonStyle(MainButton()).padding(.horizontal, 16)
                } else {
                    Button("영상 저장") { player.pause(); isSaving = true }.buttonStyle(MainButton()).disabled(film == nil).padding(.horizontal, 16).padding(.bottom, 8)
                }
            }
            if isSaving, let film { SaveSheet(film: film) { isSaving = false } }
        }
        .task { await build() }
        .onDisappear { player.close() }
    }

    private func build() async {
        failed = false
        do {
            let made = try await Film.make(model.shots, clips: model.clips)
            film = made
            player.load(made.playerItem())
            if !calm { player.play() }
        } catch { failed = !Task.isCancelled }
    }
}

struct SaveSheet: View {
    enum Phase: Equatable { case working, done(inPhotos: Bool), noPermission, noSpace, failed }
    @Environment(\.openURL) private var openURL
    let film: Film
    let close: () -> Void
    @State private var phase = Phase.working
    @State private var progress = 0.0
    @State private var attempt = 0
    private let url = URL.temporaryDirectory.appending(path: "Still.mp4")

    var body: some View {
        BottomSheet {
            switch phase {
            case .working:
                Text("영상을 만들고 있어요").font(.headline)
                ProgressView(value: progress).tint(Theme.film)
                Button("취소") { close() }.buttonStyle(QuietButton())
            case .done(let inPhotos):
                Text(inPhotos ? "사진 앱에 저장했어요" : "영상을 만들었어요").font(.headline)
                Text("\(seconds(film.frames)), 1080×1920").font(.subheadline).foregroundStyle(Theme.soft)
                ShareLink(item: url) { Text("공유하기") }.buttonStyle(MainButton())
                Button("닫기") { close() }.buttonStyle(QuietButton())
            case .noPermission:
                Text("영상은 만들었지만 사진 앱에 넣지 못했어요").font(.headline)
                Text("설정에서 사진 추가를 허용하거나, 공유하기에서 저장할 곳을 골라 주세요.").font(.subheadline).foregroundStyle(Theme.soft)
                ShareLink(item: url) { Text("공유하기") }.buttonStyle(MainButton())
                Button("설정 열기") { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }.buttonStyle(QuietButton())
                Button("닫기") { close() }.buttonStyle(QuietButton())
            case .noSpace, .failed:
                Text(phase == .noSpace ? "저장 공간이 모자라요" : "영상을 만들지 못했어요").font(.headline)
                Text(phase == .noSpace ? "편집은 그대로 있어요. 공간을 비우고 다시 저장해 주세요." : "편집은 그대로 있어요. 만드는 동안 앱을 켜 두고 다시 해 주세요.").font(.subheadline).foregroundStyle(Theme.soft)
                Button("다시 저장") { attempt += 1 }.buttonStyle(MainButton())
                Button("닫기") { close() }.buttonStyle(QuietButton())
            }
        }
        // 창이 닫히면 작업도 취소되고, 만들던 파일은 지워진다.
        .task(id: attempt) { await save() }
    }

    private func save() async {
        phase = .working
        progress = 0
        UIApplication.shared.isIdleTimerDisabled = true
        defer { UIApplication.shared.isIdleTimerDisabled = false }
        do {
            let film = film, url = url
            let work = Task.detached(priority: .userInitiated) { try await Exporter.write(film, to: url) { p in Task { @MainActor in progress = p } } }
            try await withTaskCancellationHandler { try await work.value } onCancel: { work.cancel() }
            do {
                try await Exporter.addToPhotos(url)
                phase = .done(inPhotos: true)
            } catch Exporter.Problem.noPermission { phase = .noPermission } catch { phase = .done(inPhotos: false) }
        } catch Exporter.Problem.noSpace { phase = .noSpace } catch { if !Task.isCancelled { phase = .failed } }
    }
}
