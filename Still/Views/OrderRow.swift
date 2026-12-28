import SwiftUI

/// 장면을 끌어서 순서를 바꾼다. 열 개까지 한 줄에 다 보여 옆으로 넘길 일이 없다.
struct OrderRow<Thumb: View>: View {
    private struct Grab: Equatable { let id: String, x: Double }
    @Environment(\.accessibilityReduceMotion) private var calm
    private let ids: [String], height: Double, selected: Int?
    private let thumb: (Int) -> Thumb
    private let move: (Int, Int) -> Void
    private let pick: ((Int) -> Void)?
    private let done: () -> Void
    /// 손을 떼거나 시스템이 끊어도 저절로 비워진다.
    @GestureState(resetTransaction: Transaction(animation: Theme.ease)) private var grab: Grab?
    private let gap = 6.0

    /// pick을 넘기면 누르거나 집은 장면을 고른다. done은 손을 뗀 뒤 한 번 불린다.
    init(ids: [String], height: Double = 64, selected: Int? = nil, @ViewBuilder thumb: @escaping (Int) -> Thumb,
         move: @escaping (Int, Int) -> Void, pick: ((Int) -> Void)? = nil, done: @escaping () -> Void = {}) {
        self.ids = ids
        self.height = height
        self.selected = selected
        self.thumb = thumb
        self.move = move
        self.pick = pick
        self.done = done
    }

    var body: some View {
        GeometryReader { g in
            let n = Double(max(ids.count, 1)), width = max(min(48, (g.size.width - gap * (n - 1)) / n), 1), slot = width + gap
            ZStack(alignment: .topLeading) {
                ForEach(Array(ids.enumerated()), id: \.element) { i, id in
                    let lifted = grab?.id == id
                    card(i, width: width)
                        .scaleEffect(lifted ? 1.08 : 1)
                        .shadow(color: .black.opacity(lifted ? 0.5 : 0), radius: 8, y: 4)
                        .offset(x: lifted ? grab?.x ?? 0 : Double(i) * slot)
                        .animation(lifted || calm ? nil : Theme.ease, value: i)
                        .zIndex(lifted ? 1 : 0)
                        .onTapGesture { pick?(i) }
                        .gesture(DragGesture(minimumDistance: 3, coordinateSpace: .named("order"))
                            .updating($grab) { v, state, _ in state = Grab(id: id, x: left(v, slot)) }
                            .onChanged { v in
                                guard let now = ids.firstIndex(of: id) else { return }
                                if selected != now { pick?(now) }
                                let to = Int(((left(v, slot) + width / 2) / slot).rounded(.down))
                                if to != now { move(now, to) }
                            })
                        .accessibilityElement()
                        .accessibilityLabel(tr("{0}번째 장면", i + 1))
                        .accessibilityAddTraits(i == selected ? .isSelected : [])
                        .accessibilityAction { pick?(i) }
                        .accessibilityActions {
                            if i > 0 { Button(tr("{0}번째를 앞으로", i + 1)) { move(i, i - 1); done() } }
                            if i < ids.count - 1 { Button(tr("{0}번째를 뒤로", i + 1)) { move(i, i + 1); done() } }
                        }
                }
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
            .coordinateSpace(.named("order"))
        }
        .frame(maxWidth: Double(ids.count) * (48 + gap) - gap, alignment: .leading)
        .frame(height: height)
        .sensoryFeedback(trigger: ids) { old, new in old.count == new.count ? .selection : nil }
        .onChange(of: grab == nil) { _, released in if released { done() } }
    }

    /// 끌고 있는 장면의 왼쪽 끝. 줄 밖으로는 나가지 않는다. 집은 자리는 움직이기 시작한 위치로 안다.
    private func left(_ v: DragGesture.Value, _ slot: Double) -> Double {
        min(max((v.startLocation.x / slot).rounded(.down) * slot + v.translation.width, 0), Double(ids.count - 1) * slot)
    }

    private func card(_ i: Int, width: Double) -> some View {
        Color.clear.frame(width: width, height: height)
            .overlay { thumb(i).frame(width: 48, height: height).allowsHitTesting(false) }
            .opacity(selected == nil || i == selected ? 1 : 0.6)
            .overlay(alignment: .bottomLeading) { Text("\(i + 1)").font(.footnote.weight(.semibold)).monospacedDigit().shadow(radius: 2).padding(4) }
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .clipShape(.rect(cornerRadius: 8))
            .overlay { if i == selected { RoundedRectangle(cornerRadius: 9).stroke(Theme.film, lineWidth: 2).padding(-2) } }
            .contentShape(.rect)
    }
}
