import Foundation

/// 실행 취소와 다시 실행
public struct History<Value: Equatable> {
    public private(set) var current: Value
    private var past: [Value] = [], future: [Value] = []
    private let limit: Int

    public init(_ value: Value, limit: Int = 60) { current = value; self.limit = limit }

    public var canUndo: Bool { !past.isEmpty }
    public var canRedo: Bool { !future.isEmpty }

    /// 달라졌을 때만 기록한다.
    @discardableResult
    public mutating func commit(_ value: Value) -> Bool {
        guard value != current else { return false }
        past.append(current)
        if past.count > limit { past.removeFirst() }
        future = []
        current = value
        return true
    }

    public mutating func undo() -> Value? {
        guard let v = past.popLast() else { return nil }
        future.append(current)
        current = v
        return v
    }

    public mutating func redo() -> Value? {
        guard let v = future.popLast() else { return nil }
        past.append(current)
        current = v
        return v
    }
}

extension Array {
    /// 하나를 다른 자리로 옮긴다. 자리가 범위를 벗어나면 끝으로 맞춘다.
    mutating func shift(from i: Int, to j: Int) {
        guard indices.contains(i) else { return }
        let j = Swift.min(Swift.max(j, 0), count - 1)
        if i != j { insert(remove(at: i), at: j) }
    }
}
