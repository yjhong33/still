import SwiftUI
import UIKit

/// 장면을 끌어서 순서를 바꾼다. 여섯 개까지 한눈에 보이고, 더 많으면 옆으로 밀어 본다.
///
/// 식이 길면 컴파일러가 타입을 찾다 포기하므로, 길이는 모두 CGFloat로 두고 작은 함수로 나눈다.
struct OrderRow<Thumb: View>: View {
    private struct Grab {
        let id: String
        let inset: CGFloat
        var x: CGFloat
    }

    @Environment(\.accessibilityReduceMotion) private var calm: Bool
    @State private var grab: Grab?
    private let ids: [String]
    private let height: CGFloat
    private let selected: Int?
    private let thumb: (Int) -> Thumb
    private let move: (Int, Int) -> Void
    private let pick: (Int) -> Void
    private let done: () -> Void
    private let gap: CGFloat = 6
    private let margin: CGFloat = 3
    private let largest: CGFloat = 48

    /// pick은 누르거나 집은 장면을, done은 손을 뗀 것을 알린다.
    init(ids: [String], height: CGFloat = 64, selected: Int? = nil, @ViewBuilder thumb: @escaping (Int) -> Thumb,
         move: @escaping (Int, Int) -> Void, pick: @escaping (Int) -> Void = { _ in }, done: @escaping () -> Void = {}) {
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
            scroller(space: g.size.width)
        }
        .frame(maxWidth: full, alignment: .leading)
        .frame(height: height)
        .sensoryFeedback(SensoryFeedback.selection, trigger: ids)
    }

    private func scroller(space: CGFloat) -> some View {
        let scrolls: Bool = overflows(space)
        let width: CGFloat = thumbWidth(space)
        return ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                cards(width: width, scrolls: scrolls)
            }
            .scrollDisabled(!scrolls)
            .padding(EdgeInsets(top: -margin, leading: -margin, bottom: -margin, trailing: -margin))
            .onAppear { showSelected(reader, animated: false) }
            .onChange(of: selected) { showSelected(reader, animated: true) }
            .onChange(of: ids.count) { (old: Int, now: Int) in showAdded(old, now, reader) }
        }
    }

    // MARK: 자리

    private var full: CGFloat {
        let n = CGFloat(ids.count)
        let sum: CGFloat = n * (largest + gap) - gap
        return max(sum, 0)
    }

    private func overflows(_ space: CGFloat) -> Bool { ids.count > 6 && full > space }

    /// 넘칠 때는 일곱째가 살짝 걸쳐 보여 더 있다는 것을 알린다.
    private func thumbWidth(_ space: CGFloat) -> CGFloat {
        let n = CGFloat(max(ids.count, 1))
        let gaps: CGFloat = overflows(space) ? 6 : n - 1
        let shown: CGFloat = overflows(space) ? 6.4 : n
        let fit: CGFloat = (space - gap * gaps) / shown
        return max(min(largest, fit), 1)
    }

    private func home(_ i: Int, _ width: CGFloat) -> CGFloat { CGFloat(i) * (width + gap) }

    private func index(_ x: CGFloat, _ width: CGFloat) -> Int {
        let slot: CGFloat = width + gap
        let i = Int((x / slot).rounded(.down))
        return min(max(i, 0), max(ids.count - 1, 0))
    }

    private func showSelected(_ reader: ScrollViewProxy, animated: Bool) {
        guard let selected, grab == nil else { return }
        show(selected, reader, animated: animated)
    }

    private func showAdded(_ old: Int, _ now: Int, _ reader: ScrollViewProxy) {
        guard now > old, selected == nil else { return }
        show(now - 1, reader, animated: true)
    }

    private func show(_ i: Int, _ reader: ScrollViewProxy, animated: Bool) {
        let motion: Animation? = animated && !calm ? Theme.ease : nil
        withAnimation(motion) { reader.scrollTo(i) }
    }

    // MARK: 그림

    private func cards(width: CGFloat, scrolls: Bool) -> some View {
        // 자리를 잡아 두는 빈 칸. 그 위에서 장면이 움직인다.
        HStack(spacing: gap) {
            ForEach(0..<ids.count, id: \.self) { (i: Int) in
                Color.clear.frame(width: width, height: height).id(i)
            }
        }
        .overlay(alignment: .topLeading) { stack(width) }
        .overlay { touch(width: width, scrolls: scrolls) }
        .padding(EdgeInsets(top: margin, leading: margin, bottom: margin, trailing: margin))
    }

    private func stack(_ width: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(ids, id: \.self) { (id: String) in
                placed(id, width)
            }
        }
    }

    private func placed(_ id: String, _ width: CGFloat) -> some View {
        let i: Int = ids.firstIndex(of: id) ?? 0
        let lifted: Bool = grab?.id == id
        let rest: CGFloat = home(i, width)
        let x: CGFloat = lifted ? (grab?.x ?? rest) : rest
        let size: CGFloat = lifted ? 1.08 : 1
        let layer: Double = lifted ? 1 : 0
        let still: Bool = lifted || calm
        let motion: Animation? = still ? nil : Theme.ease
        return card(i, width)
            .scaleEffect(size)
            .offset(x: x, y: 0)
            .animation(motion, value: i)
            .zIndex(layer)
            .modifier(CardVoice(index: i, count: ids.count, isSelected: i == selected, pick: pick, shift: shift))
    }

    private func card(_ i: Int, _ width: CGFloat) -> some View {
        let isSelected: Bool = i == selected
        let dimmed: Bool = selected != nil && !isSelected
        return Color.clear
            .frame(width: width, height: height)
            .overlay { thumb(i).frame(width: largest, height: height) }
            .opacity(dimmed ? 0.6 : 1)
            .overlay(alignment: .bottomLeading) { CardNumber(number: i + 1) }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay { if isSelected { CardFrame() } }
    }

    // MARK: 손가락

    private func touch(width: CGFloat, scrolls: Bool) -> some View {
        RowTouch(dragsAtOnce: !scrolls,
                 onTap: { (x: CGFloat) in pick(index(x, width)) },
                 onGrab: { (x: CGFloat) in lift(x, width) },
                 onDrag: { (x: CGFloat) in carry(x, width) },
                 onDrop: { drop() })
    }

    private func lift(_ x: CGFloat, _ width: CGFloat) {
        guard !ids.isEmpty else { return }
        let i = index(x, width)
        let start = home(i, width)
        grab = Grab(id: ids[i], inset: x - start, x: start)
        if selected != i { pick(i) }
    }

    private func carry(_ x: CGFloat, _ width: CGFloat) {
        guard let held = grab, let now = ids.firstIndex(of: held.id) else { return }
        let last = home(ids.count - 1, width)
        let left: CGFloat = min(max(x - held.inset, 0), last)
        grab = Grab(id: held.id, inset: held.inset, x: left)
        let to = index(left + width / 2, width)
        if to != now { move(now, to) }
    }

    private func drop() {
        guard grab != nil else { return }
        let motion: Animation? = calm ? nil : Theme.ease
        withAnimation(motion) { grab = nil }
        done()
    }

    private func shift(_ from: Int, _ to: Int) {
        move(from, to)
        done()
    }
}

private struct CardNumber: View {
    let number: Int
    var body: some View {
        Text(String(number)).font(.footnote.weight(.semibold)).monospacedDigit()
            .shadow(radius: 2).padding(4)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

private struct CardFrame: View {
    var body: some View { RoundedRectangle(cornerRadius: 9).stroke(Theme.film, lineWidth: 2).padding(-2) }
}

/// 끌지 않고도 VoiceOver로 고르고 옮길 수 있게 한다.
private struct CardVoice: ViewModifier {
    let index: Int, count: Int, isSelected: Bool
    let pick: (Int) -> Void
    let shift: (Int, Int) -> Void

    func body(content: Content) -> some View {
        content
            .accessibilityElement()
            .accessibilityLabel(tr("{0}번째 장면", index + 1))
            .accessibilityAddTraits(isSelected ? [.isSelected] : [])
            .accessibilityAction { pick(index) }
            .accessibilityActions { choices }
    }

    @ViewBuilder private var choices: some View {
        if index > 0 { Button(tr("{0}번째를 앞으로", index + 1)) { shift(index, index - 1) } }
        if index < count - 1 { Button(tr("{0}번째를 뒤로", index + 1)) { shift(index, index + 1) } }
    }
}

/// 누르기, 잠깐 눌러 집기, 끌기를 받는다. 바로 밀면 바깥 스크롤이 가져가므로 넘기기와 섞이지 않는다.
private struct RowTouch: UIViewRepresentable {
    /// 넘길 것이 없으면 기다리지 않고 바로 끈다.
    let dragsAtOnce: Bool
    let onTap: (CGFloat) -> Void
    let onGrab: (CGFloat) -> Void
    let onDrag: (CGFloat) -> Void
    let onDrop: () -> Void

    func makeUIView(context: Context) -> UIView {
        let v = UIView(), c = context.coordinator
        v.backgroundColor = .clear
        let hold = UILongPressGestureRecognizer(target: c, action: #selector(Coordinator.hold))
        hold.minimumPressDuration = 0.22
        c.pan = UIPanGestureRecognizer(target: c, action: #selector(Coordinator.drag))
        c.pan.maximumNumberOfTouches = 1
        c.pan.isEnabled = dragsAtOnce
        for g in [UITapGestureRecognizer(target: c, action: #selector(Coordinator.tap)), hold, c.pan!] { v.addGestureRecognizer(g) }
        return v
    }
    func updateUIView(_ v: UIView, context: Context) {
        context.coordinator.row = self
        if context.coordinator.pan.isEnabled != dragsAtOnce { context.coordinator.pan.isEnabled = dragsAtOnce }
    }
    static func dismantleUIView(_ v: UIView, coordinator: Coordinator) { coordinator.stop() }
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    @MainActor final class Coordinator: NSObject {
        var row: RowTouch
        var pan: UIPanGestureRecognizer!
        private var link: CADisplayLink?
        private weak var held: UIGestureRecognizer?

        init(_ row: RowTouch) { self.row = row }

        @objc func tap(_ g: UITapGestureRecognizer) { row.onTap(g.location(in: g.view).x) }
        @objc func hold(_ g: UILongPressGestureRecognizer) { follow(g, from: g.location(in: g.view).x) }
        @objc func drag(_ g: UIPanGestureRecognizer) { follow(g, from: g.location(in: g.view).x - g.translation(in: g.view).x) }

        private func follow(_ g: UIGestureRecognizer, from start: CGFloat) {
            switch g.state {
            case .began:
                row.onGrab(start)
                held = g
                link = CADisplayLink(target: self, selector: #selector(nudge))
                link?.add(to: .main, forMode: .common)
            case .changed: row.onDrag(g.location(in: g.view).x)
            default:
                stop()
                row.onDrop()
            }
        }

        func stop() {
            link?.invalidate()
            link = nil
            held = nil
        }

        /// 집은 채 끝에 가까이 가면 줄이 따라 넘어간다.
        @objc private func nudge() {
            guard let g = held, let v = g.view else { return stop() }
            var up = v.superview
            while let s = up, !(s is UIScrollView) { up = s.superview }
            guard let scroll = up as? UIScrollView, scroll.isScrollEnabled else { return }
            let zone: CGFloat = 36
            let width: CGFloat = scroll.bounds.width
            let offset: CGFloat = scroll.contentOffset.x
            let x: CGFloat = g.location(in: scroll).x - offset
            var push: CGFloat = 0
            if x < zone { push = (x - zone) / zone } else if x > width - zone { push = (x - width + zone) / zone }
            guard push != 0 else { return }
            let step: CGFloat = min(max(push, -1), 1) * 6
            let end: CGFloat = max(scroll.contentSize.width - width, 0)
            let to: CGFloat = min(max(offset + step, 0), end)
            guard to != offset else { return }
            scroll.contentOffset.x = to
            row.onDrag(g.location(in: v).x)
        }
    }
}
