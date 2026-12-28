import Observation
import Photos
import SwiftUI

enum Screen { case home, projects, settings, pick, edit, play }

enum Tool: String, CaseIterable, Identifiable {
    case edit, focus, preview, tone
    var name: String {
        switch self {
        case .edit: tr("편집")
        case .focus: tr("포커스")
        case .preview: tr("미리보기")
        case .tone: tr("톤")
        }
    }
    var id: Self { self }
    var icon: String {
        switch self {
        case .edit: "timeline.selection"
        case .focus: "viewfinder"
        case .preview: "play.rectangle"
        case .tone: "circle.lefthalf.filled"
        }
    }
}

struct Toast: Equatable {
    let id = UUID()
    let text: String
    var undo = false
}

@MainActor @Observable
final class AppModel {
    enum Source { case asset(PHAsset), item(NSItemProvider) }
    struct ImportJob: Equatable {
        var count: Int
        var index = 0
        var fraction = 0.0
        var fromCloud = false
    }

    static let limit = 10

    var screen = Screen.home
    /// 편집 중인 값. 손을 떼면 commit()으로 기록한다.
    var shots: [Shot] = []
    var selected = 0
    var tool = Tool.edit
    private(set) var toast: Toast?
    private(set) var importing: ImportJob?
    private(set) var clips: [String: Clip] = [:]
    private(set) var isAppending = false
    /// 최근에 고친 순서
    private(set) var projects: [Project] = []
    private(set) var current: UUID?
    let library = Library()

    private var history = History<[Shot]>([])
    @ObservationIgnored private var importTask: Task<Void, Never>?
    @ObservationIgnored private var toastTask: Task<Void, Never>?
    @ObservationIgnored private var captures: [String: CGImage] = [:]
    @ObservationIgnored private let folder: URL
    @ObservationIgnored private let store: ProjectStore
    @ObservationIgnored private var covers: [UUID: (shot: Shot, image: CGImage)] = [:]

    init(folder: URL = URL.applicationSupportDirectory.appending(path: "Still")) {
        self.folder = folder
        store = ProjectStore(folder: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    var canUndo: Bool { history.canUndo }
    var canRedo: Bool { history.canRedo }
    var room: Int { AppModel.limit - (isAppending ? shots.count : 0) }

    var shot: Shot {
        get { shots[min(selected, shots.count - 1)] }
        set { shots[min(selected, shots.count - 1)] = newValue }
    }

    // MARK: 저장과 복원

    func restore() { if projects.isEmpty { projects = store.load() } }

    /// 저장해 둔 편집을 다시 연다. 영상이 사라진 장면은 뺀다.
    func open(_ p: Project) async {
        if p.id == current, !shots.isEmpty { return screen = .edit }
        var usable: [Shot] = []
        for s in p.shots { if await open(s.clip) != nil { usable.append(s) } }
        guard !usable.isEmpty else { return say(tr("이 편집의 영상을 찾지 못했어요")) }
        begin(p.id, usable)
        tool = .edit
        screen = .edit
    }

    private func begin(_ id: UUID, _ value: [Shot]) {
        current = id
        shots = value
        selected = 0
        history = History(value)
    }

    func rename(_ p: Project, to name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        change(p.id) { $0.name = name.isEmpty ? nil : name }
    }

    func delete(_ p: Project) {
        projects.removeAll { $0.id == p.id }
        store.delete(p, others: projects)
        covers[p.id] = nil
        for s in p.shots { clips[s.clip] = nil }
        if current == p.id { current = nil; shots = []; selected = 0; history = History([]) }
        say(tr("편집을 지웠어요"))
    }

    /// 완성한 영상을 사진 앱에 저장했을 때
    func markExported() { if let current { change(current) { $0.exported = .now } } }

    private func change(_ id: UUID, _ edit: (inout Project) -> Void) {
        guard let i = projects.firstIndex(where: { $0.id == id }) else { return }
        edit(&projects[i])
        write(projects[i])
        projects.sort { $0.edited > $1.edited }
    }

    private func write(_ p: Project) {
        do { try store.save(p) } catch { say(tr("편집을 저장하지 못했어요. 저장 공간을 확인해 주세요")) }
    }

    /// 첫 장면이 멈춘 모습
    func cover(_ p: Project) async -> CGImage? {
        guard let s = p.shots.first else { return nil }
        if let c = covers[p.id], c.shot == s { return c.image }
        guard let clip = await open(s.clip), let raw = try? await clip.image(at: s.end) else { return nil }
        let made = await Task.detached(priority: .userInitiated) { Renderer.still(s, capture: raw, withPrint: true, size: CGSize(width: 270, height: 480)) }.value
        if let made { covers[p.id] = (s, made) }
        return made
    }

    @discardableResult
    private func open(_ name: String) async -> Clip? {
        if let c = clips[name] { return c }
        let c = try? await Clip(url: folder.appending(path: name))
        clips[name] = c
        return c
    }

    private func save() {
        guard let current else { return }
        change(current) { $0.shots = shots; $0.edited = .now }
    }

    // MARK: 편집

    func commit() { if history.commit(shots) { save() } }

    func undo() { apply(history.undo()) }
    func redo() { apply(history.redo()) }

    private func apply(_ value: [Shot]?) {
        guard let value else { return }
        shots = value
        selected = min(selected, max(shots.count - 1, 0))
        if shots.isEmpty { screen = .home }
        save()
    }

    /// 끄는 동안 여러 번 불린다. 기록은 손을 뗄 때 commit()으로 한 번만 한다.
    func move(from i: Int, to j: Int) {
        guard shots.indices.contains(i), shots.indices.contains(j) else { return }
        shots.shift(from: i, to: j)
        selected = j
    }

    func removeSelected() {
        guard shots.count > 1 else { return }
        shots.remove(at: selected)
        selected = min(selected, shots.count - 1)
        commit()
        say(tr("장면을 뺐어요"), undo: true)
    }

    func resetSelected() {
        let old = shot
        shot = Shot(id: old.id, clip: old.clip, frames: old.frames)
        commit()
        say(tr("이 장면을 기본값으로 돌렸어요"), undo: true)
    }

    func matchTone() {
        for i in shots.indices { shots[i].tone = shot.tone; shots[i].border = shot.border }
        commit()
        say(tr("모든 장면에 적용했어요"), undo: true)
    }

    /// 멈추는 프레임. 배경과 사진이 함께 쓰는 한 장이다.
    func capture(_ s: Shot) async -> CGImage? {
        let key = "\(s.clip) \(s.end)"
        if let c = captures[key] { return c }
        guard let im = try? await clips[s.clip]?.image(at: s.end) else { return nil }
        if captures.count >= 6 { captures.removeAll() }
        captures[key] = im
        return im
    }

    // MARK: 가져오기

    func pick(appending: Bool) { isAppending = appending; screen = .pick }

    func add(_ sources: [Source]) {
        guard !sources.isEmpty, importTask == nil else { return }
        let sources = Array(sources.prefix(room))
        importing = ImportJob(count: sources.count)
        importTask = Task {
            var made: [Shot] = [], noMotion = 0, offline = 0, broken = 0
            for (i, source) in sources.enumerated() {
                importing?.index = i
                importing?.fraction = 0
                importing?.fromCloud = false
                let name = UUID().uuidString + ".mov", url = folder.appending(path: name)
                do {
                    switch source {
                    case .asset(let a):
                        try await Importer.copy(a, to: url) { p in
                            Task { @MainActor in self.importing?.fromCloud = true; self.importing?.fraction = p }
                        }
                    case .item(let p): try await Importer.copy(p, to: url)
                    }
                    try Task.checkCancellation()
                    let clip = try await Clip(url: url)
                    clips[name] = clip
                    var s = Shot(clip: name, frames: clip.frames)
                    if let im = await capture(s), let face = await Clip.face(in: im) { s.suggest(face: face, source: clip.size) }
                    made.append(s)
                } catch {
                    try? FileManager.default.removeItem(at: url)
                    if Task.isCancelled { break }
                    switch error {
                    case Importer.Problem.noMotion: noMotion += 1
                    case Importer.Problem.network: offline += 1
                    default: broken += 1
                    }
                }
            }
            importing = nil
            importTask = nil
            if Task.isCancelled { return say(tr("가져오기를 취소했어요")) }
            let lost = offline > 0 ? tr("iCloud에서 {0}개를 받지 못했어요. 연결을 확인해 주세요", offline)
                : noMotion > 0 ? tr("움직임이 없는 사진 {0}개는 뺐어요", noMotion)
                : broken > 0 ? tr("{0}개는 읽지 못했어요", broken) : nil
            guard !made.isEmpty else { return say(lost ?? tr("가져오지 못했어요")) }
            if isAppending {
                selected = shots.count
                shots += made
                commit()
            } else {
                let p = Project(shots: made)
                projects.insert(p, at: 0)
                write(p)
                begin(p.id, made)
            }
            tool = .focus
            screen = .edit
            if let lost { say(lost) }
        }
    }

    func cancelImport() { importTask?.cancel() }

    func say(_ text: String, undo: Bool = false) {
        toastTask?.cancel()
        toast = Toast(text: text, undo: undo)
        UIAccessibility.post(notification: .announcement, argument: text)
        toastTask = Task {
            try? await Task.sleep(for: .seconds(undo ? 5 : 3.5))
            if !Task.isCancelled { toast = nil }
        }
    }

    func hideToast() { toast = nil }
}
