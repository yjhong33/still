import Observation
import Photos
import SwiftUI

enum Screen { case home, pick, edit, play }

enum Tool: String, CaseIterable, Identifiable {
    case cut = "순간", view = "화면", crop = "구도", place = "사진", tone = "톤"
    var id: Self { self }
    var icon: String {
        switch self {
        case .cut: "timeline.selection"
        case .view: "arrow.left.and.right"
        case .crop: "viewfinder"
        case .place: "photo"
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
    var tool = Tool.cut
    private(set) var toast: Toast?
    private(set) var importing: ImportJob?
    private(set) var clips: [String: Clip] = [:]
    private(set) var isAppending = false
    let library = Library()

    private var history = History<[Shot]>([])
    @ObservationIgnored private var importTask: Task<Void, Never>?
    @ObservationIgnored private var toastTask: Task<Void, Never>?
    @ObservationIgnored private var captures: [String: CGImage] = [:]
    @ObservationIgnored private let folder: URL
    @ObservationIgnored private var project: URL { folder.appending(path: "project.json") }

    init(folder: URL = URL.applicationSupportDirectory.appending(path: "Still")) {
        self.folder = folder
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

    func restore() async {
        guard shots.isEmpty, let data = try? Data(contentsOf: project),
              let saved = try? JSONDecoder().decode([Shot].self, from: data) else { return prune() }
        var usable: [Shot] = []
        for s in saved {
            if await open(s.clip) != nil { usable.append(s) }
        }
        guard shots.isEmpty else { return }
        shots = usable
        history = History(usable)
        prune()
    }

    @discardableResult
    private func open(_ name: String) async -> Clip? {
        if let c = clips[name] { return c }
        let c = try? await Clip(url: folder.appending(path: name))
        clips[name] = c
        return c
    }

    /// 어느 장면에도 쓰이지 않는 영상 복사본을 지운다. 실행 취소가 비어 있는 시작 시점에만 한다.
    private func prune() {
        let used = Set(shots.map(\.clip) + ["project.json"])
        for f in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where !used.contains(f.lastPathComponent) {
            try? FileManager.default.removeItem(at: f)
        }
    }

    private func save() {
        do { try JSONEncoder().encode(shots).write(to: project, options: .atomic) } catch { say("편집을 저장하지 못했어요. 저장 공간을 확인해 주세요") }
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

    func move(by d: Int) {
        guard shots.indices.contains(selected + d) else { return }
        shots.swapAt(selected, selected + d)
        selected += d
        commit()
    }

    func removeSelected() {
        guard shots.count > 1 else { return }
        shots.remove(at: selected)
        selected = min(selected, shots.count - 1)
        commit()
        say("장면을 뺐어요", undo: true)
    }

    func resetSelected() {
        let old = shot
        shot = Shot(id: old.id, clip: old.clip, frames: old.frames)
        commit()
        say("이 장면을 기본값으로 돌렸어요", undo: true)
    }

    func matchTone() {
        for i in shots.indices { shots[i].tone = shot.tone; shots[i].border = shot.border }
        commit()
        say("모든 장면에 적용했어요", undo: true)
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
                    if let im = await capture(s), let face = await Clip.face(in: im) { s.suggest(face: face, sourceAspect: clip.size.width / clip.size.height) }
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
            if Task.isCancelled { return say("가져오기를 취소했어요") }
            let lost = offline > 0 ? "iCloud에서 \(offline)개를 받지 못했어요. 연결을 확인해 주세요"
                : noMotion > 0 ? "움직임이 없는 사진 \(noMotion)개는 뺐어요"
                : broken > 0 ? "\(broken)개는 읽지 못했어요" : nil
            guard !made.isEmpty else { return say(lost ?? "가져오지 못했어요") }
            selected = isAppending ? shots.count : 0
            shots = (isAppending ? shots : []) + made
            commit()
            tool = .crop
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
