import XCTest
@testable import StillCore

final class CoreTests: XCTestCase {
    func shot(_ n: Int = 75) -> Shot { Shot(clip: "a.mov", frames: n) }

    func testStopsAtEndAndHolds() {
        var s = shot()
        XCTAssertEqual(s.end, 74); XCTAssertEqual(s.playing, 75); XCTAssertEqual(s.total, 120)
        s.setEnd(37); XCTAssertEqual(s.playing, 38)
    }

    func testRangeLimits() {
        var s = shot()
        s.setEnd(500); XCTAssertEqual(s.end, 74)
        s.setEnd(0); XCTAssertEqual(s.end, 14)
        s.setStart(60); XCTAssertEqual(s.start, 0)
        s.setEnd(74); s.setStart(999); XCTAssertEqual(s.playing, Shot.shortest)
        s.setStart(-4); XCTAssertEqual(s.start, 0)
    }

    func testPrintKeepsCenterForEveryRatioAndSize() {
        for r in Ratio.allCases { for w in [0.3, 0.66, 0.96] { for c in [(0.5, 0.4), (0.16, 0.12), (0.84, 0.88)] {
            var s = shot(); s.region.ratio = r; s.region.w = w; s.moveRegion(toX: c.0, y: c.1)
            let g = s.regionRect, p = s.printRect
            XCTAssertEqual(g.midX, c.0, accuracy: 1e-9); XCTAssertEqual(g.midY, c.1, accuracy: 1e-9)
            XCTAssertEqual(p.midX, g.midX, accuracy: 1e-9); XCTAssertEqual(p.midY, g.midY, accuracy: 1e-9)
            XCTAssertEqual(p.width / g.width, 0.92, accuracy: 1e-9)
            XCTAssertGreaterThanOrEqual(g.minX, -1e-9); XCTAssertLessThanOrEqual(g.maxY, 1 + 1e-9)
            XCTAssertEqual(g.width * 9 / (g.height * 16), r.value, accuracy: 1e-9)
        } } }
    }

    func testMoveAndSnapBack() {
        var s = shot()
        s.movePrint(toX: 0.1, y: -0.9, snapping: true)
        XCTAssertEqual(s.placement.dx, 0.1); XCTAssertEqual(s.placement.dy, -0.4); XCTAssertTrue(s.placement.isMoved)
        s.movePrint(toX: 0.01, y: 0.005, snapping: true); XCTAssertFalse(s.placement.isMoved)
        s.movePrint(toX: 0.01, y: 0.005, snapping: false); XCTAssertTrue(s.placement.isMoved)
    }

    func testCoverFillsCanvas() {
        let c = CGSize(width: 1080, height: 1920)
        for src in [CGSize(width: 1440, height: 1920), CGSize(width: 1920, height: 1080), CGSize(width: 900, height: 2000), c] {
            for pan in [0, 0.5, 1.0] {
                let r = coverRect(source: src, canvas: c, pan: pan)
                XCTAssertLessThanOrEqual(r.minX, 1e-6); XCTAssertGreaterThanOrEqual(r.maxX, 1080 - 1e-6)
                XCTAssertLessThanOrEqual(r.minY, 1e-6); XCTAssertGreaterThanOrEqual(r.maxY, 1920 - 1e-6)
                XCTAssertEqual(r.width / r.height, src.width / src.height, accuracy: 1e-9)
            }
        }
        XCTAssertTrue(canPan(source: CGSize(width: 3, height: 4))); XCTAssertFalse(canPan(source: CGSize(width: 9, height: 16)))
    }

    /// 제안한 담을 곳의 중심이, 화면에 실제로 그려지는 얼굴 중심과 같아야 한다.
    func testFaceSuggestionMatchesDrawing() {
        let canvas = CGSize(width: 1080, height: 1920)
        for src in [CGSize(width: 1440, height: 1920), CGSize(width: 1920, height: 1080), CGSize(width: 900, height: 2000)] {
            for x in [0.35, 0.5, 0.7] {
                var s = shot(); let f = CGRect(x: x - 0.05, y: 0.35, width: 0.1, height: 0.1)
                s.suggest(face: f, sourceAspect: src.width / src.height)
                let r = coverRect(source: src, canvas: canvas, pan: s.pan)
                XCTAssertEqual((r.minX + f.midX * r.width) / canvas.width, s.region.cx, accuracy: 1e-9)
                XCTAssertEqual((r.minY + f.midY * r.height) / canvas.height, s.region.cy, accuracy: 1e-9)
            }
        }
    }

    func testTimeline() {
        var a = shot(), b = shot(60); a.hold = 30; b.hold = 15
        XCTAssertEqual(Timeline.total([a, b]), 180)
        XCTAssertEqual(Timeline.start(of: 1, in: [a, b]), 105)
        XCTAssertTrue(Timeline.locate(104, in: [a, b]) == (0, 104))
        XCTAssertTrue(Timeline.locate(105, in: [a, b]) == (1, 0))
        XCTAssertTrue(Timeline.locate(9999, in: [a, b]) == (1, 74))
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

    func testHistory() {
        var h = History(1, limit: 3)
        XCTAssertFalse(h.commit(1)); h.commit(2); h.commit(3)
        XCTAssertEqual(h.undo(), 2); XCTAssertEqual(h.redo(), 3); XCTAssertEqual(h.undo(), 2)
        h.commit(9); XCTAssertFalse(h.canRedo); XCTAssertEqual(h.undo(), 2); XCTAssertEqual(h.undo(), 1); XCTAssertNil(h.undo())
    }

    func testProjectRoundTrip() throws {
        var s = shot(); s.setEnd(40); s.tone = .faded; s.region.ratio = .fourFive; s.pan = 0.2
        XCTAssertEqual(try JSONDecoder().decode([Shot].self, from: JSONEncoder().encode([s])), [s])
    }
}
