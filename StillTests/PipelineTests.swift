import AVFoundation
import SwiftUI
import XCTest
@testable import Still

/// 합성 영상으로 가져온 뒤부터 저장까지를 시뮬레이터에서 확인한다. 실제 Live Photo와 실기 성능은 다루지 않는다.
final class PipelineTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }
    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    /// 프레임마다 흰 막대가 오른쪽으로 움직이는 영상. rotated면 iPhone 세로 촬영처럼 눕혀 저장하고 회전값을 붙인다.
    private func movie(_ name: String, frames: Int = 60, upright: CGSize, rotated: Bool, tagged: Bool = true) async throws -> URL {
        let url = folder.appending(path: name)
        let raw = rotated ? CGSize(width: upright.height, height: upright.width) : upright
        let w = try AVAssetWriter(outputURL: url, fileType: .mov)
        var settings: [String: Any] = [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: raw.width, AVVideoHeightKey: raw.height]
        if tagged {
            settings[AVVideoColorPropertiesKey] = [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2, AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2]
        }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        if rotated { input.transform = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: upright.width, ty: 0) }
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: raw.width, kCVPixelBufferHeightKey as String: raw.height])
        w.add(input)
        XCTAssertTrue(w.startWriting())
        w.startSession(atSourceTime: .zero)
        for f in 0..<frames {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(2)) }
            var b: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &b)
            let buffer = try XCTUnwrap(b)
            CVPixelBufferLockBaseAddress(buffer, [])
            let c = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: Int(raw.width), height: Int(raw.height), bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
            c.translateBy(x: 0, y: raw.height); c.scaleBy(x: 1, y: -1) // 위가 원점
            if rotated { c.concatenate(CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: upright.width, ty: 0).inverted()) }
            c.setFillColor(CGColor(red: 0.75, green: 0.15, blue: 0.1, alpha: 1)); c.fill(CGRect(origin: .zero, size: upright))
            c.setFillColor(CGColor(red: 0.1, green: 0.25, blue: 0.7, alpha: 1)); c.fill(CGRect(x: 0, y: upright.height * 0.7, width: upright.width, height: upright.height * 0.3))
            c.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            c.fill(CGRect(x: upright.width * (0.2 + 0.6 * Double(f) / Double(frames)), y: 0, width: upright.width * 0.05, height: upright.height))
            CVPixelBufferUnlockBaseAddress(buffer, [])
            XCTAssertTrue(adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(f), timescale: 30)))
        }
        input.markAsFinished()
        await w.finishWriting()
        return url
    }

    private struct Pixels {
        let w: Int, h: Int, data: [UInt8]
        init(_ image: CGImage, width: Int = 108, height: Int = 192) {
            w = width; h = height
            var d = [UInt8](repeating: 0, count: width * height * 4)
            CGContext(data: &d, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                .draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            data = d
        }
        func at(_ x: Double, _ y: Double) -> (r: Int, g: Int, b: Int) {
            let i = (min(Int(y * Double(h)), h - 1) * w + min(Int(x * Double(w)), w - 1)) * 4
            return (Int(data[i]), Int(data[i + 1]), Int(data[i + 2]))
        }
        func difference(_ o: Pixels) -> Double { zip(data, o.data).reduce(0.0) { $0 + abs(Double($1.0) - Double($1.1)) } / Double(data.count) }
    }

    private func frames(of url: URL) async throws -> [Pixels] {
        let asset = AVURLAsset(url: url)
        let track = try await XCTUnwrapAsync(asset.loadTracks(withMediaType: .video).first)
        let reader = try AVAssetReader(asset: asset)
        let out = AVAssetReaderTrackOutput(track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        reader.add(out)
        reader.startReading()
        var all: [Pixels] = []
        while let s = out.copyNextSampleBuffer() {
            guard let b = CMSampleBufferGetImageBuffer(s) else { continue }
            let full = CIImage(cvPixelBuffer: b)
            let im = full.transformed(by: CGAffineTransform(scaleX: 216 / full.extent.width, y: 216 / full.extent.width), highQualityDownsample: true)
            all.append(Pixels(try XCTUnwrap(Renderer.context.createCGImage(im, from: CGRect(x: 0, y: 0, width: 216, height: 384)))))
        }
        return all
    }
    private func XCTUnwrapAsync<T>(_ v: T?) async throws -> T { try XCTUnwrap(v) }

    @MainActor private func attach(_ image: UIImage, _ name: String) {
        let a = XCTAttachment(image: image)
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    func testExportStopsCompletelyAndContinues() async throws {
        let a = try await Clip(url: movie("a.mov", frames: 30, upright: CGSize(width: 720, height: 960), rotated: true))
        let b = try await Clip(url: movie("b.mov", frames: 20, upright: CGSize(width: 540, height: 960), rotated: false))
        XCTAssertEqual(a.size, CGSize(width: 720, height: 960))
        XCTAssertEqual(a.frames, 30)
        var s = Shot(clip: a.name, frames: a.frames), t = Shot(clip: b.name, frames: b.frames)
        s.setEnd(19); s.framing.x = 0.3; t.border = .contact
        let film = try await Film.make([s, t], clips: [a.name: a, b.name: b])
        let url = folder.appending(path: "out.mp4")
        try await Exporter.write(film, to: url) { _ in }

        let asset = AVURLAsset(url: url)
        let video = try await XCTUnwrapAsync(asset.loadTracks(withMediaType: .video).first)
        let size = try await video.load(.naturalSize)
        XCTAssertEqual(size, CGSize(width: 1080, height: 1920))
        let sounds = try await asset.loadTracks(withMediaType: .audio)
        XCTAssertTrue(sounds.isEmpty)

        let f = try await frames(of: url)
        XCTAssertEqual(f.count, Timeline.total([s, t]))
        XCTAssertEqual(f.count, 100)
        for i in stride(from: 1, to: 17, by: 3) { XCTAssertGreaterThan(f[i].difference(f[i + 3]), 0.5, "움직이는 구간 \(i)") }
        for i in 21..<50 { XCTAssertLessThan(f[20].difference(f[i]), 0.8, "멈춘 구간 \(i)") }
        XCTAssertGreaterThan(f[19].difference(f[20]), 1, "사진이 떠야 한다")
        for i in 71..<100 { XCTAssertLessThan(f[70].difference(f[i]), 0.8, "둘째 장면의 멈춘 구간 \(i)") }
        // 위는 붉고 아래는 푸르다: 회전과 위아래가 맞다
        XCTAssertGreaterThan(f[2].at(0.05, 0.1).r, f[2].at(0.05, 0.1).b + 60)
        XCTAssertGreaterThan(f[2].at(0.05, 0.9).b, f[2].at(0.05, 0.9).r + 60)
        // 사진 안은 흑백, 밖은 컬러
        let c = f[25].at(s.focusRect.minX + 0.04, s.focusRect.midY)
        XCTAssertLessThan(max(c.r, c.g, c.b) - min(c.r, c.g, c.b), 14)
        XCTAssertGreaterThan(f[25].at(0.05, 0.1).r, f[25].at(0.05, 0.1).b + 60)
    }

    /// 사진 속 막대와 멈춘 배경의 막대가 같은 세로줄에 있어야 한다.
    func testPrintLinesUpWithFrozenBackground() async throws {
        let clip = try await Clip(url: movie("a.mov", upright: CGSize(width: 720, height: 960), rotated: true))
        var s = Shot(clip: clip.name, frames: clip.frames)
        s.setEnd(29); s.border = .none; s.zoomFocus(to: 1 / 0.92, source: clip.size) // 배경과 같은 배율
        let capture = try await clip.image(at: s.end)
        let image = try XCTUnwrap(Renderer.still(s, capture: capture, withPrint: true))
        let p = Pixels(image, width: 540, height: 960)
        func bar(_ y: Double) -> Double {
            let xs = (0..<540).filter { let c = p.at((Double($0) + 0.5) / 540, y); return min(c.r, c.g, c.b) > 200 }
            return xs.isEmpty ? -1 : Double(xs.reduce(0, +)) / Double(xs.count)
        }
        XCTAssertEqual(bar(0.05), bar(s.focusRect.midY), accuracy: 2)
        // 입자는 보이되 얼굴을 덮지 않을 만큼만. 고른 면에서 밝기 흔들림을 잰다.
        let photo = try XCTUnwrap(Renderer.photo(s, capture: capture)), q = Pixels(photo, width: photo.width, height: photo.height)
        let flat = (0..<4000).map { Double(q.at(0.05 + 0.2 * Double($0 % 80) / 80, 0.3 + 0.2 * Double($0 / 80) / 50).g) }
        let mean = flat.reduce(0, +) / 4000, spread = (flat.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / 4000).squareRoot()
        print("DIAG 입자", spread, "밝기", mean)
        XCTAssertGreaterThan(spread, 1)
        XCTAssertLessThan(spread, 7)
        await attach(UIImage(cgImage: image), "aligned")
    }

    /// 축소하면 화면 밖에 있던 원본의 양 끝이 사진에 들어온다.
    func testZoomedOutPrintShowsWholeSource() async throws {
        let clip = try await Clip(url: movie("a.mov", upright: CGSize(width: 960, height: 720), rotated: false))
        var s = Shot(clip: clip.name, frames: clip.frames)
        s.border = .none; s.zoomFocus(to: 0, source: clip.size)
        let capture = try await clip.image(at: s.end), photo = try XCTUnwrap(Renderer.photo(s, capture: capture))
        let c = s.contentRect(source: clip.size)
        XCTAssertGreaterThan(c.width, 1)
        XCTAssertEqual(Double(photo.width) / Double(photo.height), 1, accuracy: 0.02)
        // 화면 밖 자리의 밝기가 원본의 같은 자리와 흐름이 같다: 가장자리 색이 늘어진 줄이면 모두 같아진다
        let raw = Pixels(capture), p = Pixels(photo, width: photo.width, height: photo.height)
        let r = coverRect(source: clip.size, canvas: CGSize(width: 0.5625, height: 1), framing: s.framing)
        func luma(_ v: (r: Int, g: Int, b: Int)) -> Double { 0.3 * Double(v.r) + 0.59 * Double(v.g) + 0.11 * Double(v.b) }
        for y in [0.1, 0.5, 0.9] {
            let xs = (0..<200).map { (Double($0) + 0.5) / 200 }
            let a = xs.map { luma(p.at($0, y)) }
            let b = xs.map { luma(raw.at(((c.minX + $0 * c.width) * 0.5625 - r.minX) / r.width, (c.minY + y * c.height - r.minY) / r.height)) }
            let brightA = xs[a.indices.max { a[$0] < a[$1] }!], brightB = xs[b.indices.max { b[$0] < b[$1] }!]
            XCTAssertEqual(brightA, brightB, accuracy: 0.06, "가장 밝은 자리")
        }
    }

    /// 저장한 멈춘 장면과 편집 화면의 정지 미리보기가 같은 그림인지
    func testPreviewMatchesExport() async throws { try await compare(tagged: true) }
    func testPreviewMatchesExportWithoutColorTags() async throws { try await compare(tagged: false) }

    private func compare(tagged: Bool) async throws {
        let clip = try await Clip(url: movie("a.mov", frames: 24, upright: CGSize(width: 720, height: 960), rotated: true, tagged: tagged))
        var s = Shot(clip: clip.name, frames: clip.frames)
        s.zoomScene(to: 1.4, source: clip.size); s.moveScene(x: 0.05, y: 0.1, source: clip.size); s.zoomFocus(to: 1.5, source: clip.size)
        let url = folder.appending(path: "out.mp4"), small = CGSize(width: 540, height: 960)
        let film = try await Film.make([s], clips: [clip.name: clip], size: small)
        try await Exporter.write(film, to: url) { _ in }
        let last = try await XCTUnwrapAsync(frames(of: url).last)
        let capture = try await clip.image(at: s.end)
        let still = Pixels(try XCTUnwrap(Renderer.still(s, capture: capture, withPrint: true)))
        for (x, y) in [(0.05, 0.05), (0.05, 0.95), (0.4, 0.3), (0.4, 0.55)] { print("DIAG tagged=\(tagged) \(x),\(y) 저장", last.at(x, y), "미리보기", still.at(x, y)) }
        print("DIAG 원본 색 공간", capture.colorSpace?.name ?? "없음" as CFString, "차이", last.difference(still))
        XCTAssertLessThan(last.difference(still), 4)
    }

    /// 끝까지 간 뒤에도, 시스템이 세워 둔 뒤에도 이어서 재생한다.
    @MainActor func testPlaybackKeepsGoing() async throws {
        let clip = try await Clip(url: movie("a.mov", frames: 30, upright: CGSize(width: 540, height: 960), rotated: false))
        let film = try await Film.make([Shot(clip: clip.name, frames: clip.frames)], clips: [clip.name: clip])
        XCTAssertEqual(film.playerItem().videoComposition?.renderSize, CGSize(width: 720, height: 1280))
        XCTAssertEqual(film.video.renderSize, Renderer.canvas, "저장 크기는 그대로")
        let player = FilmPlayer()
        defer { player.close() }
        player.load(film.playerItem())
        player.play()
        func moves(_ why: String) async throws {
            var seen: Set<Int> = []
            for _ in 0..<40 { seen.insert(player.frame); try await Task.sleep(for: .milliseconds(100)) }
            XCTAssertGreaterThan(seen.count, 5, why)
        }
        try await Task.sleep(for: .seconds(8)) // 영상은 2초 남짓이라 여러 번 되돌아간 뒤다
        try await moves("되풀이")
        player.player.pause()
        NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        try await moves("앱으로 돌아온 뒤")
        XCTAssertFalse(player.failed)
        player.pause()
        NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        XCTAssertEqual(player.player.rate, 0, "직접 멈춘 것은 그대로 둔다")
    }

    /// 손잡이를 빠르게 끌다 취소해도, 재생과 저장에 쓰는 프레임은 받을 수 있다.
    func testScrubbingDoesNotBreakCapture() async throws {
        let clip = try await Clip(url: movie("a.mov", upright: CGSize(width: 720, height: 960), rotated: true))
        async let film = Film.make([Shot(clip: clip.name, frames: clip.frames)], clips: [clip.name: clip])
        for f in 0..<30 {
            let t = Task { try? await clip.glance(at: f) }
            try await Task.sleep(for: .milliseconds(5))
            t.cancel()
        }
        let made = try await film
        XCTAssertGreaterThan(made.frames, 0)
    }

    func testCancelLeavesNoFile() async throws {
        let clip = try await Clip(url: movie("a.mov", upright: CGSize(width: 540, height: 960), rotated: false))
        let film = try await Film.make([Shot(clip: clip.name, frames: clip.frames)], clips: [clip.name: clip])
        let url = folder.appending(path: "out.mp4")
        let job = Task { try await Exporter.write(film, to: url) { _ in } }
        try await Task.sleep(for: .milliseconds(60))
        job.cancel()
        do { try await job.value; XCTFail("취소되지 않음") } catch is CancellationError {}
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    func testBrokenAndShortFiles() async throws {
        let bad = folder.appending(path: "x.mov")
        try Data("no".utf8).write(to: bad)
        do { _ = try await Clip(url: bad); XCTFail("깨진 파일") } catch {}
        do { _ = try await Clip(url: movie("s.mov", frames: 8, upright: CGSize(width: 540, height: 960), rotated: false)); XCTFail("짧은 파일") } catch Clip.Problem.tooShort {}
    }

    @MainActor func testProjectRestores() async throws {
        let url = try await movie("a.mov", upright: CGSize(width: 720, height: 960), rotated: true)
        let shot = Shot(clip: url.lastPathComponent, frames: 60)
        try JSONEncoder().encode([shot, Shot(clip: "gone.mov", frames: 60)]).write(to: folder.appending(path: "project.json"))
        let model = AppModel(folder: folder)
        model.restore()
        XCTAssertEqual(model.projects.count, 1)
        await model.open(model.projects[0])
        XCTAssertEqual(model.shots, [shot], "영상이 사라진 장면은 빠진다")
        XCTAssertEqual(model.screen, .edit)
        model.shot.tone = .deep; model.commit()
        model.undo(); XCTAssertEqual(model.shot.tone, .plain)
        model.redo(); XCTAssertEqual(model.shot.tone, .deep)
        model.markExported(); XCTAssertEqual(model.projects[0].progress, .saved)
        model.rename(model.projects[0], to: " 겨울 ")
        let again = AppModel(folder: folder)
        again.restore()
        XCTAssertEqual(again.projects[0].name, "겨울")
        await again.open(again.projects[0])
        XCTAssertEqual(again.shot.tone, .deep)
        again.delete(again.projects[0])
        XCTAssertTrue(again.shots.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path), "지운 편집의 복사본도 지운다")
    }

    func testAppHasBothLanguages() {
        XCTAssertNotNil(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"), "App Store에 필요한 개인정보 신고")
        XCTAssertTrue(Set(Bundle.main.localizations).isSuperset(of: ["ko", "en"]), "\(Bundle.main.localizations)")
        for l in ["ko", "en"] { XCTAssertNotNil(Bundle.main.path(forResource: "InfoPlist", ofType: "strings", inDirectory: nil, forLocalization: l), l) }
    }

    /// 화면을 실제로 그려 그림으로 남긴다.
    @MainActor func testScreens() async throws {
        let demo = try XCTUnwrap(Bundle.main.url(forResource: "demo", withExtension: "mp4"))
        var shots: [Shot] = []
        for (name, range, x, y) in [("a.mp4", (0, 50), 0.52, 0.32), ("b.mp4", (112, 172), 0.47, 0.30)] {
            try FileManager.default.copyItem(at: demo, to: folder.appending(path: name))
            var s = Shot(clip: name, frames: try await Clip(url: demo).frames)
            s.setEnd(range.1); s.setStart(range.0); s.moveFocus(toX: x, y: y)
            shots.append(s)
        }
        try JSONEncoder().encode(shots).write(to: folder.appending(path: "project.json"))
        UserDefaults.standard.set("ko", forKey: Language.key)
        defer { UserDefaults.standard.removeObject(forKey: Language.key) }
        // 저장까지 마친 편집 하나를 더 둔다
        var other = Project(created: Date(timeIntervalSinceNow: -90000), shots: [shots[1]])
        other.name = "퇴근길"; other.exported = .now
        try ProjectStore(folder: folder).save(other)
        let model = AppModel(folder: folder)
        model.restore()
        XCTAssertEqual(model.projects.count, 2)
        await model.open(model.projects[0])
        XCTAssertEqual(model.shots.count, 2)
        // 끌어서 순서를 바꾸면 고른 장면이 따라가고, 실행 취소는 한 번에 되돌린다
        let order = model.shots.map(\.id)
        model.move(from: 0, to: 1); model.commit()
        XCTAssertEqual(model.shots.map(\.id), order.reversed()); XCTAssertEqual(model.selected, 1)
        model.undo(); XCTAssertEqual(model.shots.map(\.id), order)
        model.selected = 0
        model.screen = .home
        let clip = try XCTUnwrap(model.clips["a.mp4"])
        for i in 0..<2 {
            let t0 = Date()
            let source = try await clip.image(at: model.shot.end)
            let t1 = Date()
            _ = Renderer.still(model.shot, capture: source, withPrint: true)
            print("DIAG 정지 미리보기 \(i): 프레임", t1.timeIntervalSince(t0), "그리기", Date().timeIntervalSince(t1))
        }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        func shoot(_ name: String, _ size: CGSize? = nil, _ type: DynamicTypeSize = .large, wait: Double = 5, then: (() -> Void)? = nil) async throws {
            let w = UIWindow(windowScene: scene)
            if let size { w.frame = CGRect(origin: .zero, size: size) }
            w.rootViewController = UIHostingController(rootView: RootView().environment(model).dynamicTypeSize(type))
            w.makeKeyAndVisible()
            if let then { try await Task.sleep(for: .seconds(2)); then() }
            try await Task.sleep(for: .seconds(wait))
            attach(UIGraphicsImageRenderer(bounds: w.bounds).image { _ in w.drawHierarchy(in: w.bounds, afterScreenUpdates: true) }, name)
            w.isHidden = true
        }
        try await shoot("1-home", wait: 6)
        try await shoot("1-home-large", CGSize(width: 375, height: 667), .accessibility3, wait: 3)
        model.screen = .projects; try await shoot("1-projects")
        model.screen = .settings; try await shoot("1-settings", wait: 2)
        model.screen = .edit
        for t in Tool.allCases { model.tool = t; try await shoot("2-edit-\(t)") }
        model.tool = .edit
        try await shoot("3-small", CGSize(width: 375, height: 667))
        try await shoot("4-large-text", nil, .accessibility2)
        // 모서리까지 끌고 확대한 포커스와, 확대한 화면
        model.tool = .focus
        model.shot.zoomFocus(to: 1.8, source: clip.size); model.shot.moveFocus(toX: 1, y: 0)
        try await shoot("6-focus-corner")
        model.shot.zoomFocus(to: 0, source: clip.size)
        try await shoot("6-focus-out")
        model.shot.zoomFocus(to: 1, source: clip.size); model.shot.moveFocus(toX: 0.52, y: 0.32)
        model.shot.zoomScene(to: 1.6, source: clip.size)
        model.tool = .edit
        try await shoot("7-edit-zoomed")
        // 탭을 누르면 바로 재생되는지
        try await shoot("8-preview-plays", wait: 8) { model.tool = .preview }
        model.screen = .play
        try await shoot("5-play", wait: 14)
        try await shoot("5-play-small", CGSize(width: 375, height: 667), wait: 8)
        // 고른 순서를 끄는 줄: 두 장, 여섯 장, 열 장. 열 장은 옆으로 넘치고, 아래 줄은 고른 끝 장면까지 넘어가 있다
        let rows = UIHostingController(rootView: OrderBoard())
        let board = UIWindow(windowScene: scene)
        board.rootViewController = rows
        board.makeKeyAndVisible()
        try await Task.sleep(for: .seconds(1))
        attach(UIGraphicsImageRenderer(bounds: board.bounds).image { _ in board.drawHierarchy(in: board.bounds, afterScreenUpdates: true) }, "1-order")
        board.isHidden = true
        UserDefaults.standard.set("en", forKey: Language.key)
        model.screen = .home; try await shoot("9-en-home", CGSize(width: 375, height: 667), wait: 3)
        model.screen = .settings; try await shoot("9-en-settings", wait: 2)
        model.screen = .edit; model.tool = .focus; try await shoot("9-en-edit", wait: 3)
        try await shoot("9-en-large", nil, .accessibility2, wait: 2)
    }
}

private struct OrderBoard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            pair(2)
            pair(6)
            pair(10)
        }
        .padding(16).frame(width: 375).background(Theme.background).foregroundStyle(Theme.ink)
    }

    @ViewBuilder private func pair(_ n: Int) -> some View {
        let ids: [String] = (0..<n).map { String($0) }
        OrderRow(ids: ids, thumb: paint, move: { _, _ in })
        OrderRow(ids: ids, height: 56, selected: n - 1, thumb: paint, move: { _, _ in })
    }

    private func paint(_ i: Int) -> Color { Color(hue: Double(i) / 10, saturation: 0.5, brightness: 0.6) }
}
