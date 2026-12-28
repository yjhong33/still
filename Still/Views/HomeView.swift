import AVFoundation
import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var film = FilmPlayer()

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Still").font(.system(size: 34, weight: .medium, design: .serif)).accessibilityAddTraits(.isHeader)
                Text(tr("움직이다가, 딱 멈춘 한 장")).font(.title2.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 16)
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
            Button(tr("Live Photo 고르기")) { model.pick(appending: false) }.buttonStyle(MainButton()).padding(.horizontal, 16).padding(.vertical, 16)
        }
        .onAppear {
            guard let url = Bundle.main.url(forResource: "demo", withExtension: "mp4") else { return }
            film.load(AVPlayerItem(url: url))
            if !calm { film.play() }
        }
        .onDisappear { film.close() }
    }
}
