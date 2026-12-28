import XCTest
@testable import StillCore

final class CoreTests: XCTestCase {
    func shot(_ n: Int = 75) -> Shot { Shot(clip: "a.mov", frames: n) }

    func testStopsAtEndAndHoldsForOneSecond() {
        var s = shot()
        XCTAssertEqual(s.end, 74); XCTAssertEqual(s.playing, 75); XCTAssertEqual(s.total, 105)
        s.setEnd(37); XCTAssertEqual(s.playing, 38); XCTAssertEqual(s.total - s.playing, 30)
    }

    func testRangeLimits() {
        var s = shot()
        s.setEnd(500); XCTAssertEqual(s.end, 74)
        s.setEnd(0); XCTAssertEqual(s.end, 14)
        s.setStart(60); XCTAssertEqual(s.start, 0)
        s.setEnd(74); s.setStart(999); XCTAssertEqual(s.playing, Shot.shortest)
        s.setStart(-4); XCTAssertEqual(s.start, 0)
    }

    /// 어디로 끌어도 사각형은 화면 안에 있고, 크기와 모양이 변하지 않는다.
    func testFocusNeverShrinksAtEdges() {
        for r in Ratio.allCases { for w in [0.24, 0.66, 0.96] { for x in stride(from: -0.5, through: 1.5, by: 0.25) { for y in stride(from: -0.5, through: 1.5, by: 0.25) {
            var s = shot(); s.setRatio(r); s.setFocusWidth(w); s.moveFocus(toX: x, y: y)
            let f = s.focusRect
            XCTAssertEqual(f.width, w, accuracy: 1e-9)
            XCTAssertEqual(f.width * 9 / (f.height * 16), r.value, accuracy: 1e-9)
            inside(f)
            for src in sources { for z in [0, 1, 3.0] { s.zoomFocus(to: z, source: src); covered(s, src) } }
        } } } }
    }

    /// 사진에 담기는 곳은 언제나 원본 안이고, 사각형과 비율이 같다.
    func covered(_ s: Shot, _ src: CGSize, line: UInt = #line) {
        let one = CGSize(width: 0.5625, height: 1), r = coverRect(source: src, canvas: one, framing: s.framing), c = s.contentRect(source: src), f = s.focusRect
        XCTAssertGreaterThanOrEqual(c.minX * 0.5625, r.minX - 1e-9, line: line); XCTAssertLessThanOrEqual(c.maxX * 0.5625, r.maxX + 1e-9, line: line)
        XCTAssertGreaterThanOrEqual(c.minY, r.minY - 1e-9, line: line); XCTAssertLessThanOrEqual(c.maxY, r.maxY + 1e-9, line: line)
        XCTAssertEqual(c.width / c.height, f.width / f.height, accuracy: 1e-9, line: line)
    }

    /// 축소하면 화면 밖으로 잘린 옆까지 담고, 사각형을 키워도 빈 곳이 없다.
    func testFocusZoomsOutToWholeSource() {
        let src = sources[0]
        var s = shot(); s.setFocusWidth(0.5); s.moveFocus(toX: 0.5, y: 0.5)
        s.zoomFocus(to: 0, source: src)
        XCTAssertEqual(s.contentRect(source: src).width, 4.0 / 3, accuracy: 1e-9)
        XCTAssertLessThan(s.focusZoom(source: src), 0.5)
        s.setFocusWidth(0.96); covered(s, src)
        XCTAssertGreaterThan(s.focusZoom(source: src), s.focus.zoom)
        let before = s.contentRect(source: src)
        s.zoomFocus(to: s.focusZoom(source: src), source: src)
        XCTAssertEqual(s.contentRect(source: src), before, "두 손가락을 대는 순간 튀지 않는다")
    }

    func inside(_ r: CGRect, line: UInt = #line) {
        XCTAssertGreaterThanOrEqual(r.minX, -1e-9, line: line); XCTAssertGreaterThanOrEqual(r.minY, -1e-9, line: line)
        XCTAssertLessThanOrEqual(r.maxX, 1 + 1e-9, line: line); XCTAssertLessThanOrEqual(r.maxY, 1 + 1e-9, line: line)
    }

    /// 손가락을 조금씩 옮기면 사각형도 조금씩만 변한다.
    func testCornerDragIsSmoothAndAnchored() {
        for r in Ratio.allCases { for c in Corner.allCases {
            var s = shot(); s.setRatio(r); s.setFocusWidth(0.5); s.moveFocus(toX: 0.5, y: 0.5)
            let from = s, a = from.focusRect
            var last = a
            for i in 0...200 {
                let t = Double(i - 100) / 100
                s = from; s.dragCorner(c, x: c.x * t, y: c.y * t)
                let f = s.focusRect
                inside(f)
                XCTAssertEqual(c.x > 0 ? f.minX : f.maxX, c.x > 0 ? a.minX : a.maxX, accuracy: 1e-9)
                XCTAssertEqual(c.y > 0 ? f.minY : f.maxY, c.y > 0 ? a.minY : a.maxY, accuracy: 1e-9)
                if i > 0 { XCTAssertLessThan(abs(f.width - last.width), 0.03) }
                last = f
            }
            s = from; let h = a.height / a.width
            s.dragCorner(c, x: c.x * 0.1, y: c.y * 0.1 * h); XCTAssertEqual(s.focus.w, 0.6, accuracy: 1e-9)
        } }
    }

    func testCornerHitLeavesMiddleForMoving() {
        let size = CGSize(width: 200, height: 356)
        for w in [0.24, 0.6, 0.96] {
            var s = shot(); s.setFocusWidth(w); s.moveFocus(toX: 0.5, y: 0.5)
            let f = s.focusRect
            XCTAssertNil(s.corner(at: CGPoint(x: 100, y: 178), in: size))
            XCTAssertEqual(s.corner(at: CGPoint(x: f.maxX * 200 + 5, y: f.maxY * 356 + 5), in: size), .bottomRight)
            XCTAssertEqual(s.corner(at: CGPoint(x: f.minX * 200 + 5, y: f.minY * 356 - 5), in: size), .topLeft)
        }
    }

    func testFocusZoomNarrowsAroundCenter() {
        let src = sources[0]
        var s = shot(); s.setFocusWidth(0.5); s.moveFocus(toX: 0.5, y: 0.5)
        XCTAssertEqual(s.contentRect(source: src).width, 0.5 / 0.92, accuracy: 1e-9)
        s.zoomFocus(to: 2, source: src)
        XCTAssertEqual(s.contentRect(source: src).width, 0.5 / 1.84, accuracy: 1e-9)
        XCTAssertEqual(s.contentRect(source: src).midX, 0.5, accuracy: 1e-9); XCTAssertEqual(s.contentRect(source: src).midY, 0.5, accuracy: 1e-9)
        s.zoomFocus(to: 99, source: src); XCTAssertEqual(s.focus.zoom, 4)
    }

    let sources = [CGSize(width: 1440, height: 1920), CGSize(width: 1920, height: 1080), CGSize(width: 900, height: 2000), CGSize(width: 1080, height: 1920)]

    func testSceneAlwaysFillsCanvas() {
        let c = CGSize(width: 1080, height: 1920)
        for src in sources { for zoom in [0.2, 1, 1.7, 9] { for d in [-3, -0.2, 0, 0.2, 3.0] {
            var s = shot(); s.zoomScene(to: zoom, source: src); s.moveScene(x: d, y: -d, source: src)
            let r = coverRect(source: src, canvas: c, framing: s.framing)
            XCTAssertLessThanOrEqual(r.minX, 1e-6); XCTAssertGreaterThanOrEqual(r.maxX, 1080 - 1e-6)
            XCTAssertLessThanOrEqual(r.minY, 1e-6); XCTAssertGreaterThanOrEqual(r.maxY, 1920 - 1e-6)
            XCTAssertEqual(r.width / r.height, src.width / src.height, accuracy: 1e-9)
        } } }
    }

    /// 끈 만큼 그림이 움직이고, 확대해도 화면 가운데가 그대로다.
    func testSceneFollowsFingerAndKeepsCenter() {
        let c = CGSize(width: 1080, height: 1920), src = sources[0]
        var s = shot(); s.zoomScene(to: 2, source: src)
        let a = coverRect(source: src, canvas: c, framing: s.framing)
        s.moveScene(x: 0.1, y: -0.05, source: src)
        let b = coverRect(source: src, canvas: c, framing: s.framing)
        XCTAssertEqual(b.minX - a.minX, 108, accuracy: 1e-6); XCTAssertEqual(b.minY - a.minY, -96, accuracy: 1e-6)
        s.zoomScene(to: 3, source: src)
        let d = coverRect(source: src, canvas: c, framing: s.framing)
        XCTAssertEqual((540 - b.minX) / b.width, (540 - d.minX) / d.width, accuracy: 1e-9)
        XCTAssertEqual((960 - b.minY) / b.height, (960 - d.minY) / d.height, accuracy: 1e-9)
    }

    /// 화면을 키우고 옮겨도 사각형 가운데의 사람은 그대로다.
    func testFocusFollowsSubject() {
        let one = CGSize(width: 1080, height: 1920)
        for src in sources {
            var s = shot(); s.setFocusWidth(0.3); s.moveFocus(toX: 0.55, y: 0.45)
            func subject() -> CGPoint {
                let r = coverRect(source: src, canvas: one, framing: s.framing)
                return CGPoint(x: (s.focus.cx * 1080 - r.minX) / r.width, y: (s.focus.cy * 1920 - r.minY) / r.height)
            }
            let before = subject()
            s.zoomScene(to: 2, source: src); s.moveScene(x: 0.1, y: 0.08, source: src)
            XCTAssertEqual(subject().x, before.x, accuracy: 1e-9); XCTAssertEqual(subject().y, before.y, accuracy: 1e-9)
            XCTAssertEqual(s.focus.w, 0.3); inside(s.focusRect)
        }
    }

    /// 제안한 사각형의 중심이, 화면에 실제로 그려지는 얼굴 중심과 같아야 한다.
    func testFaceSuggestionMatchesDrawing() {
        let canvas = CGSize(width: 1080, height: 1920)
        for src in sources.prefix(3) { for x in [0.4, 0.5, 0.6] {
            var s = shot(); let f = CGRect(x: x - 0.05, y: 0.35, width: 0.1, height: 0.1)
            s.suggest(face: f, source: src)
            let r = coverRect(source: src, canvas: canvas, framing: s.framing)
            XCTAssertEqual((r.minX + f.midX * r.width) / canvas.width, s.focus.cx, accuracy: 1e-9)
            XCTAssertEqual((r.minY + f.midY * r.height) / canvas.height, s.focus.cy, accuracy: 1e-9)
        } }
    }

    /// 먼저 설치한 버전에서 하던 편집이 열려야 한다.
    func testReadsFirstVersionProject() throws {
        let old = """
        [{"id":"6F9619FF-8B86-4D01-B42D-00C04FC964FF","clip":"a.mov","frames":75,"start":3,"end":60,"hold":72,"pan":0.2,
          "region":{"cx":0.84,"cy":0.4,"w":0.6,"ratio":"4:5"},"placement":{"scale":0.92,"dx":0,"dy":0,"settle":false},"tone":"deep","border":"contact"}]
        """
        let s = try JSONDecoder().decode([Shot].self, from: Data(old.utf8))[0]
        XCTAssertEqual(s.start, 3); XCTAssertEqual(s.end, 60); XCTAssertEqual(s.total, 88)
        XCTAssertEqual(s.framing.x, 0.2); XCTAssertEqual(s.focus.ratio, .fourFive); XCTAssertEqual(s.focus.w, 0.6)
        XCTAssertEqual(s.focus.cx, 0.7, accuracy: 1e-9); XCTAssertEqual(s.tone, .deep); XCTAssertEqual(s.border, .contact)
    }

    func testTimeline() {
        let a = shot(), b = shot(60)
        XCTAssertEqual(Timeline.total([a, b]), 195)
        XCTAssertEqual(Timeline.start(of: 1, in: [a, b]), 105)
        XCTAssertTrue(Timeline.locate(104, in: [a, b]) == (0, 104))
        XCTAssertTrue(Timeline.locate(105, in: [a, b]) == (1, 0))
        XCTAssertTrue(Timeline.locate(9999, in: [a, b]) == (1, 89))
    }

    func testToneCurveLiftsDarkScenes() {
        var dark = [Int](repeating: 0, count: 256); for v in 5..<90 { dark[v] = 100 }
        let c = ToneCurve(histogram: dark), t = c.table(.plain)
        XCTAssertEqual(t.count, 768); XCTAssertGreaterThan(t[60 * 3], 60)
        for tone in Tone.allCases {
            let g = c.table(tone); XCTAssertTrue((1..<256).allSatisfy { g[$0 * 3 + 1] >= g[$0 * 3 - 2] })
        }
        _ = ToneCurve(histogram: [Int](repeating: 0, count: 256)).table(.deep)
    }

    // MARK: 편집 여러 개 저장

    private func store() throws -> ProjectStore {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        return ProjectStore(folder: folder)
    }
    private func names(_ s: ProjectStore) throws -> Set<String> { Set(try FileManager.default.contentsOfDirectory(atPath: s.folder.path)) }

    func testProjectsAreKeptSeparately() throws {
        let s = try store()
        for n in ["a.mov", "b.mov", "lost.mov"] { try Data("x".utf8).write(to: s.folder.appendingPathComponent(n)) }
        let a = Project(created: Date(timeIntervalSince1970: 100), shots: [Shot(clip: "a.mov", frames: 75)])
        var b = Project(created: Date(timeIntervalSince1970: 200), shots: [Shot(clip: "b.mov", frames: 75)])
        b.name = "여행"
        try s.save(a); try s.save(b)
        XCTAssertEqual(s.load(), [b, a])
        XCTAssertEqual(try names(s), ["a.mov", "b.mov", "projects"], "쓰지 않는 복사본만 지운다")
        s.delete(b, others: [a])
        XCTAssertEqual(s.load(), [a]); XCTAssertEqual(try names(s), ["a.mov", "projects"])
    }

    /// 편집이 하나뿐이던 버전에서 올라와도 하던 편집과 영상이 남는다.
    func testMovesSingleProjectIntoList() throws {
        let s = try store(), shots = [Shot(clip: "a.mov", frames: 75), Shot(clip: "b.mov", frames: 60)]
        for n in ["a.mov", "b.mov"] { try Data("x".utf8).write(to: s.folder.appendingPathComponent(n)) }
        try JSONEncoder().encode(shots).write(to: s.folder.appendingPathComponent("project.json"))
        let first = s.load()
        XCTAssertEqual(first.map(\.shots), [shots]); XCTAssertEqual(s.load(), first)
        XCTAssertEqual(try names(s), ["a.mov", "b.mov", "projects"])
    }

    func testUnreadableProjectNeverLosesClips() throws {
        let s = try store()
        try s.save(Project(shots: [shot()]))
        try Data("{".utf8).write(to: s.folder.appendingPathComponent("projects/broken.json"))
        try Data("x".utf8).write(to: s.folder.appendingPathComponent("maybe.mov"))
        XCTAssertEqual(s.load().count, 1); XCTAssertTrue(try names(s).contains("maybe.mov"))
    }

    func testProgress() {
        var p = Project(created: Date(timeIntervalSince1970: 100), shots: [])
        XCTAssertEqual(p.progress, .editing)
        p.exported = Date(timeIntervalSince1970: 150); XCTAssertEqual(p.progress, .saved)
        p.edited = Date(timeIntervalSince1970: 200); XCTAssertEqual(p.progress, .changedAfterSaving)
    }

    // MARK: 영어

    /// 화면의 모든 한국어 문구가 tr()을 거치고, 영어가 있고, 넣는 값의 자리가 같아야 한다.
    func testEveryPhraseHasEnglish() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Still")
        let quoted = try NSRegularExpression(pattern: "(tr\\()?\"([^\"]*)\"")
        var used: Set<String> = []
        for case let url as URL in FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)! where url.pathExtension == "swift" && url.lastPathComponent != "English.swift" {
            for line in try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n") where !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
                let text = line as NSString
                for m in quoted.matches(in: line, range: NSRange(location: 0, length: text.length)) {
                    let phrase = text.substring(with: m.range(at: 2))
                    if m.range(at: 1).location != NSNotFound { used.insert(phrase) }
                    else if phrase != "한국어" { XCTAssertNil(phrase.range(of: "[가-힣]", options: .regularExpression), "tr() 없음: \(phrase)") }
                }
            }
        }
        XCTAssertGreaterThan(used.count, 100)
        XCTAssertEqual(used.subtracting(english.keys), [], "영어 없음"); XCTAssertEqual(Set(english.keys).subtracting(used), [], "쓰지 않음")
        for (k, v) in english {
            XCTAssertNil(v.range(of: "[가-힣]", options: .regularExpression), k)
            for i in 0..<3 { XCTAssertEqual(k.contains("{\(i)}"), v.contains("{\(i)}"), k) }
        }
    }

    func testShift() {
        var a = ["a", "b", "c", "d"]
        a.shift(from: 0, to: 2); XCTAssertEqual(a, ["b", "c", "a", "d"])
        a.shift(from: 3, to: 0); XCTAssertEqual(a, ["d", "b", "c", "a"])
        a.shift(from: 1, to: 99); XCTAssertEqual(a, ["d", "c", "a", "b"])
        a.shift(from: 2, to: -5); XCTAssertEqual(a, ["a", "d", "c", "b"])
        a.shift(from: 9, to: 0); XCTAssertEqual(a, ["a", "d", "c", "b"])
    }

    func testHistory() {
        var h = History(1, limit: 3)
        XCTAssertFalse(h.commit(1)); h.commit(2); h.commit(3)
        XCTAssertEqual(h.undo(), 2); XCTAssertEqual(h.redo(), 3); XCTAssertEqual(h.undo(), 2)
        h.commit(9); XCTAssertFalse(h.canRedo); XCTAssertEqual(h.undo(), 2); XCTAssertEqual(h.undo(), 1); XCTAssertNil(h.undo())
    }

    func testProjectRoundTrip() throws {
        var s = shot(); s.setEnd(40); s.tone = .faded; s.setRatio(.fourFive); s.zoomFocus(to: 2, source: sources[0]); s.framing.x = 0.2; s.framing.zoom = 1.5
        XCTAssertEqual(try JSONDecoder().decode([Shot].self, from: JSONEncoder().encode([s])), [s])
    }
}
