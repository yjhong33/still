import Foundation

/// 편집 하나. 장면들과 언제 고치고 저장했는지를 담는다.
public struct Project: Codable, Equatable, Identifiable, Sendable {
    public enum Progress: Sendable { case editing, saved, changedAfterSaving }

    public let id: UUID
    public var name: String?
    public let created: Date
    public var edited: Date
    /// 완성한 영상을 사진 앱에 마지막으로 저장한 때
    public var exported: Date?
    public var shots: [Shot]

    public init(id: UUID = UUID(), created: Date = .now, shots: [Shot]) {
        self.id = id
        self.created = created
        edited = created
        self.shots = shots
    }

    public var progress: Progress {
        guard let exported else { return .editing }
        return exported >= edited ? .saved : .changedAfterSaving
    }
}

/// 편집마다 파일 하나로 저장한다. 영상 복사본은 folder에, 편집은 folder/projects에 둔다.
public struct ProjectStore: Sendable {
    public let folder: URL
    private var projects: URL { folder.appendingPathComponent("projects") }
    /// 편집을 하나만 저장하던 버전의 파일
    private var old: URL { folder.appendingPathComponent("project.json") }

    public init(folder: URL) { self.folder = folder }

    private func file(_ id: UUID) -> URL { projects.appendingPathComponent(id.uuidString + ".json") }

    public func save(_ p: Project) throws {
        try FileManager.default.createDirectory(at: projects, withIntermediateDirectories: true)
        try JSONEncoder().encode(p).write(to: file(p.id), options: .atomic)
    }

    /// 최근에 고친 순서로 읽는다. 읽지 못한 파일이 하나라도 있으면 영상 복사본을 정리하지 않는다.
    public func load() -> [Project] {
        let fm = FileManager.default
        var complete = true
        if fm.fileExists(atPath: old.path) {
            if let data = try? Data(contentsOf: old), let shots = try? JSONDecoder().decode([Shot].self, from: data) {
                let date = (try? fm.attributesOfItem(atPath: old.path)[.modificationDate] as? Date) ?? .now
                // 새 파일을 쓴 뒤에만 옛 파일을 지운다.
                if shots.isEmpty || (try? save(Project(created: date, shots: shots))) != nil { try? fm.removeItem(at: old) } else { complete = false }
            } else { complete = false }
        }
        var all: [Project] = []
        for f in (try? fm.contentsOfDirectory(at: projects, includingPropertiesForKeys: nil)) ?? [] where f.pathExtension == "json" {
            if let data = try? Data(contentsOf: f), let p = try? JSONDecoder().decode(Project.self, from: data) { all.append(p) } else { complete = false }
        }
        if complete { sweep(keeping: all) }
        return all.sorted { $0.edited > $1.edited }
    }

    /// 편집을 지우고, 다른 편집이 쓰지 않는 영상 복사본도 지운다.
    public func delete(_ p: Project, others: [Project]) {
        try? FileManager.default.removeItem(at: file(p.id))
        let used = Set(others.flatMap(\.shots).map(\.clip))
        for name in Set(p.shots.map(\.clip)) where !used.contains(name) { try? FileManager.default.removeItem(at: folder.appendingPathComponent(name)) }
    }

    private func sweep(keeping all: [Project]) {
        let used = Set(all.flatMap(\.shots).map(\.clip) + ["projects", "project.json"])
        for f in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where !used.contains(f.lastPathComponent) {
            try? FileManager.default.removeItem(at: f)
        }
    }
}
