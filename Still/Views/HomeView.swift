import AVFoundation
import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var film = FilmPlayer()
    @State private var showsCredit = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Still").font(.system(size: 34, weight: .medium, design: .serif)).accessibilityAddTraits(.isHeader)
                Spacer()
                IconButton("gearshape", tr("설정")) { model.screen = .settings }
            }
            .padding(.leading, 16).padding(.trailing, 4)
            PlayerLayerView(player: film.player)
                .aspectRatio(9 / 16, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 12))
                .overlay { if !film.isPlaying { Image(systemName: "play.fill").font(.title).padding(20).background(.black.opacity(0.55), in: .circle) } }
                .onTapGesture { film.toggle() }
                .accessibilityElement()
                .accessibilityLabel(tr("예시 영상. 움직이던 영상이 멈추고 흑백 사진이 얹혀요"))
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { film.toggle() }
                .frame(maxHeight: .infinity)
            Button { showsCredit = true } label: {
                HStack(spacing: 4) {
                    Text(tr("예시 영상: Intel IoT DevKit · CC BY 4.0 이용 허락")).lineLimit(1).minimumScaleFactor(0.7)
                    Image(systemName: "info.circle")
                }
                .font(.footnote).foregroundStyle(Theme.soft).frame(minHeight: 44).contentShape(.rect)
            }
            .buttonStyle(.plain).padding(.horizontal, 16)
            if model.projects.isEmpty { Text(tr("움직이다가, 딱 멈춘 한 장")).padding(.bottom, 16) } else { recent }
            Button(tr("Live Photo 고르기")) { model.pick(appending: false) }.buttonStyle(MainButton()).padding(.horizontal, 16).padding(.bottom, 8)
        }
        .onAppear {
            guard let url = Bundle.main.url(forResource: "demo", withExtension: "mp4") else { return }
            film.load(AVPlayerItem(url: url))
            if !calm { film.play() }
        }
        .onDisappear { film.close() }
        .sheet(isPresented: $showsCredit) {
            ScrollView { DemoCredit().padding(24) }.foregroundStyle(Theme.ink).background(Theme.face.ignoresSafeArea()).presentationDetents([.medium, .large])
        }
    }

    private var recent: some View {
        VStack(spacing: 0) {
            HStack {
                Text(tr("최근 편집")).font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                Button(tr("모두 보기")) { model.screen = .projects }.font(.subheadline).foregroundStyle(Theme.film).frame(minHeight: 44)
            }
            .padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(model.projects.prefix(8)) { p in
                        Button { Task { await model.open(p) } } label: { ProjectCover(project: p).frame(width: 63, height: 112) }
                            .buttonStyle(.plain)
                            .accessibilityLabel(p.title).accessibilityValue(p.summary)
                    }
                }
                .padding(.horizontal, 16)
            }
            .frame(height: 112)
            .padding(.bottom, 16)
        }
    }
}

/// 예시 영상의 출처와 이용 조건. CC BY 4.0이 요구하는 내용을 모두 담는다.
struct DemoCredit: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(tr("예시 영상")).font(.headline)
            Text(tr("원본: Intel IoT DevKit sample-videos의 driver-action-recognition.mp4"))
            Text(tr("이용 허락: Creative Commons 저작자표시 4.0 국제(CC BY 4.0). 출처를 밝히면 상업적 이용, 수정, 재배포가 허용돼요."))
            Text(tr("바꾼 점: 9:16으로 자르고, 일부 장면을 멈춘 뒤 흑백으로 바꿨어요."))
            Text(tr("원본은 보증 없이 제공돼요. Intel이 Still을 후원하거나 보증한다는 뜻은 아니에요."))
            Link(tr("원본 영상 보기"), destination: URL(string: "https://github.com/intel-iot-devkit/sample-videos")!).frame(minHeight: 48)
            Link(tr("CC BY 4.0 전문 보기"), destination: URL(string: "https://creativecommons.org/licenses/by/4.0/legalcode")!).frame(minHeight: 48)
        }
        .font(.subheadline)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
