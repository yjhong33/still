import AVFoundation
import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var film = FilmPlayer()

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
                .accessibilityLabel(tr("예시 카툰. 움직이던 그림이 멈추고 흑백 사진이 얹혀요"))
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { film.toggle() }
                .frame(maxHeight: .infinity)
            Text(tr("예시 카툰은 Still을 위해 직접 그렸어요")).font(.footnote).foregroundStyle(Theme.soft).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 16).padding(.vertical, 14)
            if model.projects.isEmpty { Text(tr("움직이다가, 딱 멈춘 한 장")).padding(.bottom, 16) } else { recent }
            Button(tr("Live Photo 고르기")) { model.pick(appending: false) }.buttonStyle(MainButton()).padding(.horizontal, 16).padding(.bottom, 8)
        }
        .onAppear {
            guard let url = Bundle.main.url(forResource: "demo", withExtension: "mp4") else { return }
            film.load(AVPlayerItem(url: url))
            if !calm { film.play() }
        }
        .onDisappear { film.close() }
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
