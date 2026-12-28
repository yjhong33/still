import AVFoundation
import SwiftUI

@main
struct StillApp: App {
    @State private var model = AppModel()

    init() {
        // 소리 없는 영상만 재생하므로, 듣고 있던 음악을 끊지 않는다.
        try? FileManager.default.removeItem(at: SaveSheet.folder) // 지난번에 공유하려고 만든 영상
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .task { model.restore() }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var calm
    @AppStorage(Language.key) private var language = Language.system.rawValue

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: 0) {
                switch model.screen {
                case .home: HomeView()
                case .projects: ProjectsView()
                case .settings: SettingsView()
                case .pick: PickerView()
                case .edit: EditorView()
                case .play: PlayView()
                }
                if [.home, .projects, .settings].contains(model.screen) { TabBar() }
            }
        }
        .id(language)
        .environment(\.locale, Language.locale)
        .overlay { if let job = model.importing { ImportSheet(job: job) } }
        .overlay(alignment: .top) { if let toast = model.toast { ToastView(toast: toast) } }
        .animation(calm ? nil : Theme.ease, value: model.screen)
        .animation(calm ? nil : Theme.ease, value: model.toast)
        .foregroundStyle(Theme.ink)
        .tint(Theme.film)
        .preferredColorScheme(.dark)
    }
}

/// 처음 화면의 아래 탭
private struct TabBar: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        HStack(spacing: 0) {
            tab(.home, "house", tr("홈"))
            tab(.projects, "square.stack", tr("최근 편집"))
            tab(.settings, "gearshape", tr("설정"))
        }
        .padding(.horizontal, 16)
        .overlay(alignment: .top) { Theme.line.frame(height: 1) }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func tab(_ screen: Screen, _ icon: String, _ name: String) -> some View {
        let on = model.screen == screen
        return Button { model.screen = screen } label: {
            VStack(spacing: 4) {
                Image(systemName: icon).symbolVariant(on ? .fill : .none).font(.system(size: 19)).frame(height: 22)
                Text(name).font(.footnote).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: 56)
            .foregroundStyle(on ? Theme.film : Theme.soft)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
