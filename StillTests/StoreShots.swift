import SwiftUI
import XCTest
@testable import Still

/// App Store 스크린샷에 쓸 실제 화면을 6.9형 크기로 남긴다. 다른 기기에서는 건너뛴다.
final class StoreShots: XCTestCase {
    @MainActor func testStoreScreens() async throws {
        try XCTSkipUnless(UIScreen.main.nativeBounds.width == 1320, "6.9형 전용")
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let clips = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "docs/store/clips")
        let spots: [(x: Double, y: Double)] = [(0.52, 0.36), (0.5, 0.5), (0.54, 0.5)]
        var shots: [Shot] = []
        for i in 0..<3 {
            let name = "\(i).mp4"
            try FileManager.default.copyItem(at: clips.appending(path: name), to: folder.appending(path: name))
            var s = Shot(clip: name, frames: try await Clip(url: folder.appending(path: name)).frames)
            s.setEnd(s.frames - 3)
            s.setFocusWidth(0.8)
            s.moveFocus(toX: spots[i].x, y: spots[i].y)
            shots.append(s)
        }
        shots[2].border = .contact
        let store = ProjectStore(folder: folder)
        let day = 86400.0
        var others = [Project(created: Date(timeIntervalSinceNow: -2 * day), shots: [shots[1], shots[2]]), Project(created: Date(timeIntervalSinceNow: -9 * day), shots: [shots[2], shots[0], shots[1]])]
        others[0].exported = .now
        others[1].exported = .now
        for p in others { try store.save(p) }
        let main = Project(shots: shots)
        try store.save(main)

        let keys = ["knowsEditTouch", "knowsFocusTouch"]
        keys.forEach { UserDefaults.standard.set(true, forKey: $0) }
        defer { (keys + [Language.key]).forEach { UserDefaults.standard.removeObject(forKey: $0) } }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        for language in ["ko", "en"] {
            UserDefaults.standard.set(language, forKey: Language.key)
            let model = AppModel(folder: folder)
            model.restore()
            let mine = try XCTUnwrap(model.projects.first { $0.id == main.id })
            model.rename(mine, to: language == "ko" ? "바람 부는 날" : "A windy day")
            for (p, name) in zip(others, language == "ko" ? ["할머니와 풍선껌", "지난 주말"] : ["Grandma’s bubble gum", "Last weekend"]) {
                model.rename(try XCTUnwrap(model.projects.first { $0.id == p.id }), to: name)
            }
            await model.open(try XCTUnwrap(model.projects.first { $0.id == main.id }))
            let w = UIWindow(windowScene: scene)
            w.rootViewController = UIHostingController(rootView: RootView().environment(model))
            w.makeKeyAndVisible()
            func shoot(_ name: String, wait: Double) async throws {
                try await Task.sleep(for: .seconds(wait))
                let image = UIGraphicsImageRenderer(bounds: w.bounds).image { _ in w.drawHierarchy(in: w.bounds, afterScreenUpdates: true) }
                let a = XCTAttachment(image: image)
                a.name = "store-\(language)-\(name)"
                a.lifetime = .keepAlways
                add(a)
            }
            model.tool = .edit; try await shoot("cut", wait: 8)
            model.tool = .focus; try await shoot("focus", wait: 4)
            model.selected = 2; model.tool = .tone; try await shoot("tone", wait: 8)
            model.screen = .projects; try await shoot("projects", wait: 6)
            // 언제 멈추는지는 기기 속도에 달려 있어 몇 장 남기고 고른다
            model.screen = .play
            for i in 0..<6 { try await shoot("play\(i)", wait: i == 0 ? 7 : 0.8) }
            w.isHidden = true
            w.rootViewController = nil
        }
    }
}
