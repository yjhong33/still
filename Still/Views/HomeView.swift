import AVFoundation
import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var film = FilmPlayer()
    @State private var showsInfo = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Still").font(.system(size: 34, weight: .medium, design: .serif)).accessibilityAddTraits(.isHeader)
                Spacer()
                IconButton("info.circle", "앱 정보") { showsInfo = true }
            }
            .padding(.leading, 16).padding(.trailing, 4)
            PlayerLayerView(player: film.player)
                .aspectRatio(9 / 16, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 12))
                .overlay { if !film.isPlaying { Image(systemName: "play.fill").font(.title).padding(20).background(.black.opacity(0.55), in: .circle) } }
                .onTapGesture { film.toggle() }
                .accessibilityElement()
                .accessibilityLabel("예시 영상. 움직이던 영상이 멈추고 흑백 사진이 얹혀요")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { film.toggle() }
                .frame(maxHeight: .infinity)
            Text("움직이다가, 딱 멈춘 한 장").padding(.vertical, 16)
            Button("Live Photo 고르기") { model.pick(appending: false) }.buttonStyle(MainButton()).padding(.horizontal, 16)
            Button("하던 편집 이어서 하기") { model.screen = .edit }.buttonStyle(QuietButton())
                .opacity(model.shots.isEmpty ? 0 : 1).disabled(model.shots.isEmpty).accessibilityHidden(model.shots.isEmpty)
        }
        .onAppear {
            guard let url = Bundle.main.url(forResource: "demo", withExtension: "mp4") else { return }
            film.load(AVPlayerItem(url: url))
            if !calm { film.play() }
        }
        .onDisappear { film.close() }
        .sheet(isPresented: $showsInfo) { InfoView().presentationDetents([.medium, .large]) }
    }
}

struct InfoView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("사진은 이 iPhone 안에서만 처리해요").font(.headline)
                Text("Still은 고른 Live Photo의 영상을 앱 안에 복사해 편집해요. 원본은 바꾸지 않고, 서버로 보내지 않아요. 계정, 광고, 추적도 없어요.")
                Text("iCloud에만 있는 사진은 iOS가 내려받아요.")
                Text("예시 영상").font(.headline).padding(.top, 12)
                Text("Intel IoT DevKit sample-videos, CC BY 4.0. 9:16으로 자르고 일부를 흑백으로 바꿨어요.")
                Link("sample-videos 보기", destination: URL(string: "https://github.com/intel-iot-devkit/sample-videos")!).frame(minHeight: 48)
                Link("CC BY 4.0 보기", destination: URL(string: "https://creativecommons.org/licenses/by/4.0/")!).frame(minHeight: 48)
            }
            .font(.subheadline)
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(24)
        }
        .background(Theme.face)
    }
}
