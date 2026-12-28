import SwiftUI

extension Project {
    var title: String { name ?? created.formatted(.dateTime.month().day().hour().minute().locale(Language.locale)) }
    var summary: String { tr("장면 {0}개 · {1}", shots.count, seconds(Timeline.total(shots))) }
    var progressText: String {
        switch progress {
        case .editing: tr("편집 중")
        case .saved: tr("저장함")
        case .changedAfterSaving: tr("저장한 뒤 수정함")
        }
    }
}

struct ProjectCover: View {
    @Environment(AppModel.self) private var model
    let project: Project
    @State private var image: CGImage?
    var body: some View {
        Theme.face
            .overlay { if let image { Image(decorative: image, scale: 1).resizable().scaledToFill() } }
            .clipShape(.rect(cornerRadius: 8))
            .contentShape(.rect)
            .task(id: project.shots.first) { image = await model.cover(project) }
    }
}

struct ProjectsView: View {
    @Environment(AppModel.self) private var model
    @State private var renaming: Project?
    @State private var deleting: Project?
    @State private var name = ""

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text(tr("최근 편집")).font(.headline).accessibilityAddTraits(.isHeader)
                HStack { IconButton("chevron.left", tr("뒤로")) { model.screen = .home }; Spacer() }
            }
            .padding(.horizontal, 4)
            if model.projects.isEmpty {
                Spacer()
                Text(tr("아직 편집이 없어요")).font(.headline)
                Spacer()
                Button(tr("Live Photo 고르기")) { model.pick(appending: false) }.buttonStyle(MainButton()).padding(.horizontal, 16).padding(.bottom, 8)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) { ForEach(model.projects) { row($0) } }.padding(.leading, 16).padding(.trailing, 4)
                }
            }
        }
        .alert(tr("이름 바꾸기"), isPresented: Binding { renaming != nil } set: { if !$0 { renaming = nil } }, presenting: renaming) { p in
            TextField(p.title, text: $name)
            Button(tr("취소"), role: .cancel) {}
            Button(tr("완료")) { model.rename(p, to: name) }
        }
        .alert(tr("이 편집을 지울까요?"), isPresented: Binding { deleting != nil } set: { if !$0 { deleting = nil } }, presenting: deleting) { p in
            Button(tr("취소"), role: .cancel) {}
            Button(tr("지우기"), role: .destructive) { model.delete(p) }
        } message: { _ in Text(tr("되돌릴 수 없어요. 사진 앱의 원본과 저장한 영상은 그대로 있어요.")) }
    }

    private func row(_ p: Project) -> some View {
        HStack(spacing: 0) {
            Button { Task { await model.open(p) } } label: {
                HStack(spacing: 12) {
                    ProjectCover(project: p).frame(width: 54, height: 96)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(p.title).font(.headline).lineLimit(2)
                        Text(p.summary).font(.subheadline).foregroundStyle(Theme.soft).monospacedDigit()
                        HStack(spacing: 4) {
                            if p.progress == .saved { Image(systemName: "checkmark") }
                            Text(p.progressText)
                        }
                        .font(.footnote).foregroundStyle(p.progress == .saved ? Theme.film : Theme.soft)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            Menu {
                Button(tr("이름 바꾸기"), systemImage: "pencil") { name = p.name ?? ""; renaming = p }
                Button(tr("지우기"), systemImage: "trash", role: .destructive) { deleting = p }
            } label: { Image(systemName: "ellipsis").frame(width: 48, height: 48).contentShape(.rect) }
                .foregroundStyle(Theme.ink)
                .accessibilityLabel(tr("{0} 더 보기", p.title))
        }
        .padding(.vertical, 8)
    }
}
