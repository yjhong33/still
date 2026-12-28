import AVFoundation
import SwiftUI

@main
struct StillApp: App {
    @State private var model = AppModel()

    init() {
        // 소리 없는 영상만 재생하므로, 듣고 있던 음악을 끊지 않는다.
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .task { await model.restore() }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            switch model.screen {
            case .home: HomeView()
            case .pick: PickerView()
            case .edit: EditorView()
            case .play: PlayView()
            }
        }
        .overlay { if let job = model.importing { ImportSheet(job: job) } }
        .overlay(alignment: .top) { if let toast = model.toast { ToastView(toast: toast) } }
        .animation(calm ? nil : Theme.ease, value: model.screen)
        .animation(calm ? nil : Theme.ease, value: model.toast)
        .foregroundStyle(Theme.ink)
        .tint(Theme.film)
        .preferredColorScheme(.dark)
    }
}
