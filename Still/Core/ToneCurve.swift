import Foundation

/// 흑백 인화 곡선. 어두운 장면에서도 얼굴이 떠오르도록 양 끝을 펴고 중간 밝기를 맞춘다.
public struct ToneCurve: Equatable, Sendable {
    public let low: Double, high: Double, gamma: Double

    public init(histogram: [Int]) {
        precondition(histogram.count == 256)
        let n = Double(max(histogram.reduce(0, +), 1))
        var lo = 0, hi = 255, sum = 0.0
        while lo < 100 {
            sum += Double(histogram[lo])
            if sum >= n * 0.02 { break }
            lo += 1
        }
        sum = 0
        while hi > 150 {
            sum += Double(histogram[hi])
            if sum >= n * 0.02 { break }
            hi -= 1
        }
        low = Double(lo)
        high = Double(hi)
        var mean = 0.0
        for v in 0..<256 { mean += Double(histogram[v]) * min(max((Double(v) - low) / (high - low), 0), 1) }
        gamma = min(max(log(0.37) / log(min(max(mean / n, 0.05), 0.9)), 0.52), 1.1)
    }

    /// 밝기 0~255마다의 RGB
    public func table(_ tone: Tone) -> [UInt8] {
        let s = tone.style
        return (0..<256).flatMap { v -> [UInt8] in
            var y = 10 + 236 * pow(min(max((Double(v) - low) / (high - low), 0), 1), gamma)
            y = (y - 118) * s.contrast + 118 + s.lift * (1 - y / 255)
            return s.tint.map { UInt8(min(max(y * $0, 0), 255).rounded()) }
        }
    }
}

public extension Tone {
    var style: (contrast: Double, lift: Double, tint: [Double], grain: Double) {
        switch self {
        case .plain: (1.2, 0, [1, 1, 1], 7)
        case .deep: (1.45, -6, [0.98, 1, 1.02], 9)
        case .faded: (0.9, 22, [1.03, 1, 0.945], 13)
        }
    }
}

public extension Border {
    /// 사진 폭 대비 테두리 두께. 사진 바깥에 더하므로 사진 크기는 그대로다.
    var edges: (left: Double, top: Double, right: Double, bottom: Double, radius: Double) {
        switch self {
        case .thin: (0.013, 0.013, 0.013, 0.013, 0.02)
        case .contact: (0.012, 0.026, 0.046, 0.036, 0.006)
        case .strip: (0.044, 0, 0.026, 0, 0)
        case .none: (0, 0, 0, 0, 0)
        }
    }
}
