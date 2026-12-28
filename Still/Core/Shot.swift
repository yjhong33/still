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

/// 사진에 담을 곳
public struct Region: Codable, Equatable, Sendable {
    public var cx = 0.5, cy = 0.4, w = 0.66
    public var ratio = Ratio.square
    public init() {}
}

/// 담은 사진을 화면에 얹는 방법
public struct Placement: Codable, Equatable, Sendable {
    public var scale = 0.92, dx = 0.0, dy = 0.0
    public var settle = false
    public init() {}
    public var isMoved: Bool { abs(dx) > 0.0005 || abs(dy) > 0.0005 }
}

/// 장면 하나. 원본 영상은 건드리지 않고 이 값만 저장한다.
/// 배경은 start부터 end까지 재생되고, end에서 멈추며, 멈춘 그 프레임이 사진이 된다.
public struct Shot: Codable, Equatable, Identifiable, Sendable {
    public static let shortest = 15
    public static let holdRange = 15...150

    public let id: UUID
    public let clip: String
    public let frames: Int
    public private(set) var start = 0
    public private(set) var end: Int
    public var hold = 45
    public var pan = 0.5
    public var region = Region()
    public var placement = Placement()
    public var tone = Tone.plain
    public var border = Border.thin

    public init(id: UUID = UUID(), clip: String, frames: Int) {
        self.id = id
        self.clip = clip
        self.frames = max(frames, Shot.shortest)
        end = self.frames - 1
    }

    public var playing: Int { end - start + 1 }
    public var total: Int { playing + hold }

    public mutating func setStart(_ f: Int) { start = min(max(f, 0), end - Shot.shortest + 1) }
    public mutating func setEnd(_ f: Int) { end = min(max(f, start + Shot.shortest - 1), frames - 1) }

    public mutating func moveRegion(toX x: Double, y: Double) {
        region.cx = min(max(x, 0.16), 0.84)
        region.cy = min(max(y, 0.12), 0.88)
    }

    /// 원래 자리 가까이 오면 붙는다.
    public mutating func movePrint(toX x: Double, y: Double, snapping: Bool) {
        let near = snapping && abs(x) < 0.018 && abs(y) < 0.011
        placement.dx = near ? 0 : min(max(x, -0.4), 0.4)
        placement.dy = near ? 0 : min(max(y, -0.4), 0.4)
    }

    /// 담을 곳. 중심을 지키고, 화면을 넘으면 크기만 줄인다.
    public var regionRect: CGRect {
        let r = region.ratio.value, k = 9.0 / 16
        let w = min(region.w, 2 * min(region.cx, 1 - region.cx), 2 * min(region.cy, 1 - region.cy) * r / k)
        let h = w * k / r
        return CGRect(x: region.cx - w / 2, y: region.cy - h / 2, width: w, height: h)
    }

    /// 사진이 놓일 곳. 담은 곳과 같은 중심에서 줄이고, 옮긴 만큼만 더한다.
    public var printRect: CGRect {
        let g = regionRect, k = placement.scale
        return CGRect(x: g.minX + g.width * (1 - k) / 2 + placement.dx,
                      y: g.minY + g.height * (1 - k) / 2 + placement.dy,
                      width: g.width * k, height: g.height * k)
    }

    /// 얼굴 위치 제안. 원본 좌표의 얼굴 사각형으로 화면 위치와 담을 곳의 시작값만 잡는다.
    public mutating func suggest(face: CGRect, sourceAspect a: Double) {
        let k = 9.0 / 16
        var x = face.midX, y = face.midY, w = face.width
        if a > k { // 원본이 더 넓다: 좌우로 창을 옮긴다
            let window = k / a
            pan = min(max((face.midX - window / 2) / (1 - window), 0), 1)
            x = (face.midX - pan * (1 - window)) / window
            w = face.width / window
        } else { // 원본이 더 길다: 위아래 가운데를 쓴다
            let window = a / k
            y = (face.midY - (1 - window) / 2) / window
        }
        region.w = min(max(w * 2.2, 0.45), 0.9)
        moveRegion(toX: x, y: y)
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

/// 원본을 9:16 화면에 꽉 채우는 위치. 결과는 화면 픽셀 좌표(왼쪽 위 원점).
public func coverRect(source: CGSize, canvas: CGSize, pan: Double) -> CGRect {
    let k = max(canvas.width / source.width, canvas.height / source.height)
    let w = source.width * k, h = source.height * k
    return CGRect(x: -(w - canvas.width) * pan, y: -(h - canvas.height) / 2, width: w, height: h)
}

/// 좌우로 옮길 여지가 있는 원본인지
public func canPan(source: CGSize) -> Bool { source.width / source.height > 9.0 / 16 + 0.008 }
