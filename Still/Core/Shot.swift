import Foundation

/// 시간은 모두 30fps 프레임, 위치는 9:16 화면 기준 0~1(왼쪽 위가 원점)이다.
public let fps = 30

public enum Ratio: String, Codable, CaseIterable, Sendable {
    case square = "1:1", fourFive = "4:5", threeFour = "3:4", tall = "9:16"
    public var value: Double {
        switch self {
        case .square: 1
        case .fourFive: 0.8
        case .threeFour: 0.75
        case .tall: 0.5625
        }
    }
}

public enum Tone: String, Codable, CaseIterable, Sendable { case plain, deep, faded }
public enum Border: String, Codable, CaseIterable, Sendable { case thin, contact, strip, none }

/// 원본을 9:16 화면에 놓는 방법. x와 y는 남는 부분을 어느 쪽으로 자를지(0~1)다.
public struct Framing: Codable, Equatable, Sendable {
    public static let zoomRange = 1.0...4.0
    public var x = 0.5, y = 0.5, zoom = 1.0
    public init() {}
}

/// 멈출 때 뜨는 사진. 사각형의 자리와 크기, 그 안의 확대다.
public struct Focus: Codable, Equatable, Sendable {
    public static let widthRange = 0.24...0.96
    public static let maxZoom = 4.0
    public var cx = 0.5, cy = 0.4, w = 0.66
    public var ratio = Ratio.square
    public var zoom = 1.0
    public init() {}
}

public enum Corner: CaseIterable, Sendable {
    case topLeft, topRight, bottomLeft, bottomRight
    public var x: Double { self == .topLeft || self == .bottomLeft ? -1 : 1 }
    public var y: Double { self == .topLeft || self == .topRight ? -1 : 1 }
}

/// 장면 하나. 원본 영상은 건드리지 않고 이 값만 저장한다.
/// 배경은 start부터 end까지 재생되고, end에서 멈추며, 멈춘 그 프레임이 사진이 된다.
public struct Shot: Codable, Equatable, Identifiable, Sendable {
    public static let shortest = 15
    /// 사진이 뜬 채 멈춰 있는 시간. 1초로 고정한다.
    public static let hold = 30
    /// 사진은 배경보다 살짝 작게 보여 한 장이 얹힌 느낌을 낸다.
    static let shrink = 0.92
    private static let k = 9.0 / 16

    public let id: UUID
    public let clip: String
    public let frames: Int
    public private(set) var start = 0
    public private(set) var end: Int
    public var framing = Framing()
    public private(set) var focus = Focus()
    public var tone = Tone.plain
    public var border = Border.thin

    public init(id: UUID = UUID(), clip: String, frames: Int) {
        self.id = id
        self.clip = clip
        self.frames = max(frames, Shot.shortest)
        end = self.frames - 1
    }

    public var playing: Int { end - start + 1 }
    public var total: Int { playing + Shot.hold }

    public mutating func setStart(_ f: Int) { start = min(max(f, 0), end - Shot.shortest + 1) }
    public mutating func setEnd(_ f: Int) { end = min(max(f, start + Shot.shortest - 1), frames - 1) }

    // MARK: 화면에 놓기

    /// 화면 가운데에 있던 곳을 가운데에 둔 채 확대한다.
    public mutating func zoomScene(to zoom: Double, source: CGSize) {
        let one = CGSize(width: Shot.k, height: 1)
        let old = coverRect(source: source, canvas: one, framing: framing)
        let u = (one.width / 2 - old.minX) / old.width, v = (one.height / 2 - old.minY) / old.height
        framing.zoom = min(max(zoom, Framing.zoomRange.lowerBound), Framing.zoomRange.upperBound)
        let new = coverRect(source: source, canvas: one, framing: framing)
        framing.x = Shot.share(u * new.width - one.width / 2, of: new.width - one.width)
        framing.y = Shot.share(v * new.height - one.height / 2, of: new.height - one.height)
        followFocus(from: old, source: source)
    }

    /// 화면 폭과 높이를 1로 본 만큼 끌어 옮긴다. 빈 곳이 보이기 전에 멈춘다.
    public mutating func moveScene(x dx: Double, y dy: Double, source: CGSize) {
        let one = CGSize(width: Shot.k, height: 1)
        let r = coverRect(source: source, canvas: one, framing: framing)
        framing.x = Shot.share(-r.minX - dx * one.width, of: r.width - one.width)
        framing.y = Shot.share(-r.minY - dy * one.height, of: r.height - one.height)
        followFocus(from: r, source: source)
    }

    /// 화면을 옮기거나 키워도 사각형은 담고 있던 사람을 따라간다.
    private mutating func followFocus(from old: CGRect, source: CGSize) {
        let one = CGSize(width: Shot.k, height: 1), new = coverRect(source: source, canvas: one, framing: framing)
        let u = (focus.cx * one.width - old.minX) / old.width, v = (focus.cy - old.minY) / old.height
        moveFocus(toX: (new.minX + u * new.width) / one.width, y: new.minY + v * new.height)
    }

    private static func share(_ v: Double, of spare: Double) -> Double { spare < 1e-6 ? 0.5 : min(max(v / spare, 0), 1) }

    // MARK: 포커스

    private var heightPerWidth: Double { Shot.k / focus.ratio.value }

    /// 사진이 놓이는 사각형. 언제나 화면 안에 있고, 옮겨도 크기가 변하지 않는다.
    public var focusRect: CGRect {
        let h = focus.w * heightPerWidth
        return CGRect(x: focus.cx - focus.w / 2, y: focus.cy - h / 2, width: focus.w, height: h)
    }

    /// 화면을 1로 본 원본 전체의 자리. 화면 밖으로 잘린 곳까지 포함한다.
    private func sourceRect(_ source: CGSize) -> CGRect {
        let r = coverRect(source: source, canvas: CGSize(width: Shot.k, height: 1), framing: framing)
        return CGRect(x: r.minX / Shot.k, y: r.minY, width: r.width / Shot.k, height: r.height)
    }

    /// 사진을 확대·축소할 수 있는 범위. 축소는 사각형이 원본으로 꽉 차는 데까지다.
    public func focusZoomRange(source: CGSize) -> ClosedRange<Double> {
        let r = focusRect, s = sourceRect(source)
        return max(r.width / s.width, r.height / s.height) / Shot.shrink...Focus.maxZoom
    }

    /// 실제로 쓰는 배율. 사각형을 키워 원본이 모자라면 그만큼 확대된다.
    public func focusZoom(source: CGSize) -> Double { max(focus.zoom, focusZoomRange(source: source).lowerBound) }

    /// 사각형에 담기는 범위. 축소하면 화면 밖으로 잘린 원본까지 담는다.
    public func contentRect(source: CGSize) -> CGRect {
        let r = focusRect, s = sourceRect(source), scale = Shot.shrink * focusZoom(source: source)
        let w = r.width / scale, h = r.height / scale
        return CGRect(x: max(min(r.midX - w / 2, s.maxX - w), s.minX), y: max(min(r.midY - h / 2, s.maxY - h), s.minY), width: w, height: h)
    }

    public mutating func moveFocus(toX x: Double, y: Double) {
        let w = focus.w / 2, h = w * heightPerWidth
        focus.cx = min(max(x, w), 1 - w)
        focus.cy = min(max(y, h), 1 - h)
    }

    /// 가운데를 지키며 크기를 바꾼다.
    public mutating func setFocusWidth(_ w: Double) {
        focus.w = min(max(w, Focus.widthRange.lowerBound), Focus.widthRange.upperBound)
        moveFocus(toX: focus.cx, y: focus.cy)
    }

    public mutating func setRatio(_ r: Ratio) { focus.ratio = r; moveFocus(toX: focus.cx, y: focus.cy) }

    public mutating func zoomFocus(to zoom: Double, source: CGSize) {
        let range = focusZoomRange(source: source)
        focus.zoom = min(max(zoom, range.lowerBound), range.upperBound)
    }

    /// 모서리를 끈다. 맞은편 모서리는 움직이지 않는다.
    public mutating func dragCorner(_ c: Corner, x dx: Double, y dy: Double) {
        let r = focusRect, q = heightPerWidth
        let ax = c.x > 0 ? r.minX : r.maxX, ay = c.y > 0 ? r.minY : r.maxY
        let room = min(c.x > 0 ? 1 - ax : ax, (c.y > 0 ? 1 - ay : ay) / q, Focus.widthRange.upperBound)
        let w = max(min(focus.w + (dx * c.x + dy * c.y / q) / 2, room), Focus.widthRange.lowerBound)
        focus.w = w
        focus.cx = ax + c.x * w / 2
        focus.cy = ay + c.y * w * q / 2
    }

    /// 손가락이 닿은 모서리. 사각형 안쪽으로는 폭의 30%까지만 잡아 가운데를 남긴다.
    public func corner(at p: CGPoint, in size: CGSize, reach: Double = 28) -> Corner? {
        let r = focusRect, w = r.width * size.width, h = r.height * size.height
        return Corner.allCases.first { c in
            let x = (p.x - (c.x > 0 ? r.maxX : r.minX) * size.width) * c.x
            let y = (p.y - (c.y > 0 ? r.maxY : r.minY) * size.height) * c.y
            return x < reach && y < reach && x > -min(reach, w * 0.3) && y > -min(reach, h * 0.3)
        }
    }

    /// 얼굴 위치 제안. 원본 좌표의 얼굴 사각형으로 화면 위치와 사각형의 시작값만 잡는다.
    public mutating func suggest(face: CGRect, source: CGSize) {
        let one = CGSize(width: Shot.k, height: 1)
        var r = coverRect(source: source, canvas: one, framing: framing)
        framing.x = Shot.share(face.midX * r.width - one.width / 2, of: r.width - one.width)
        r = coverRect(source: source, canvas: one, framing: framing)
        setFocusWidth(min(max(face.width * r.width / one.width * 2.2, 0.45), 0.9))
        moveFocus(toX: (r.minX + face.midX * r.width) / one.width, y: r.minY + face.midY * r.height)
    }

    // MARK: 저장 형식

    private enum Key: String, CodingKey { case id, clip, frames, start, end, framing, focus, tone, border, pan, region }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        try c.encode(id, forKey: .id)
        try c.encode(clip, forKey: .clip)
        try c.encode(frames, forKey: .frames)
        try c.encode(start, forKey: .start)
        try c.encode(end, forKey: .end)
        try c.encode(framing, forKey: .framing)
        try c.encode(focus, forKey: .focus)
        try c.encode(tone, forKey: .tone)
        try c.encode(border, forKey: .border)
    }

    /// 첫 버전(pan, region)으로 저장한 편집도 읽는다.
    public init(from decoder: Decoder) throws {
        struct OldRegion: Decodable { let cx, cy, w: Double; let ratio: Ratio }
        let c = try decoder.container(keyedBy: Key.self)
        self.init(id: try c.decode(UUID.self, forKey: .id), clip: try c.decode(String.self, forKey: .clip), frames: try c.decode(Int.self, forKey: .frames))
        setEnd(try c.decode(Int.self, forKey: .end))
        setStart(try c.decode(Int.self, forKey: .start))
        tone = try c.decode(Tone.self, forKey: .tone)
        border = try c.decode(Border.self, forKey: .border)
        if let f = try c.decodeIfPresent(Framing.self, forKey: .framing) { framing = f }
        else if let pan = try c.decodeIfPresent(Double.self, forKey: .pan) { framing.x = pan }
        if let f = try c.decodeIfPresent(Focus.self, forKey: .focus) { focus = f }
        else if let r = try c.decodeIfPresent(OldRegion.self, forKey: .region) {
            focus.ratio = r.ratio
            setFocusWidth(r.w)
            moveFocus(toX: r.cx, y: r.cy)
        }
    }
}

/// 장면을 이어 붙인 전체 시간
public enum Timeline {
    public static func total(_ shots: [Shot]) -> Int { shots.reduce(0) { $0 + $1.total } }

    public static func start(of index: Int, in shots: [Shot]) -> Int { total(Array(shots.prefix(index))) }

    public static func locate(_ frame: Int, in shots: [Shot]) -> (index: Int, frame: Int) {
        var t = max(frame, 0), i = 0
        while i < shots.count - 1, t >= shots[i].total { t -= shots[i].total; i += 1 }
        return (i, shots.isEmpty ? 0 : min(t, shots[i].total - 1))
    }
}

/// 원본을 화면에 꽉 채우는 위치(왼쪽 위 원점). 빈 곳은 생기지 않는다.
public func coverRect(source: CGSize, canvas: CGSize, framing: Framing) -> CGRect {
    let k = max(canvas.width / source.width, canvas.height / source.height) * framing.zoom
    let w = source.width * k, h = source.height * k
    return CGRect(x: -(w - canvas.width) * framing.x, y: -(h - canvas.height) * framing.y, width: w, height: h)
}
