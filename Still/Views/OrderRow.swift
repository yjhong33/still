import SwiftUI
import UIKit

/// 장면을 끌어서 순서를 바꾼다. 여섯 개까지 한눈에 보이고, 더 많으면 옆으로 밀어 본다.
struct OrderRow<Thumb: View>: View {
    private struct Grab { let id: String, inset: Double; var x: Double }
    @Environment(\.accessibilityReduceMotion) private var calm
    private let ids: [String], height: Double, selected: Int?
    private let thumb: (Int) -> Thumb
    private let move: (Int, Int) -> Void
    private let pick: ((Int) -> Void)?
    private let done: () -> Void
    @State private var grab: Grab?
    private let gap = 6.0, edge = 3.0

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
            let scrolls: Bool = overflows(g.size.width)
            let width: Double = thumbWidth(g.size.width)
            ScrollViewReader { reader in
                ScrollView(.horizontal, showsIndicators: false) {
                    cards(width, scrolls: scrolls).padding(edge)
                }
                .scrollDisabled(!scrolls)
                .padding(-edge) // 고른 표시와 들어 올린 사진이 잘리지 않을 자리
                .onAppear { if let selected { reader.scrollTo(selected) } }
                .onChange(of: selected) { _, now in if let now, grab == nil { show(now, reader) } }
                .onChange(of: ids.count) { old, now in if now > old, selected == nil { show(now - 1, reader) } }
            }
        }
        .frame(maxWidth: full, alignment: .leading)
        .frame(height: height)
        .sensoryFeedback(trigger: ids) { old, new in old.count == new.count ? .selection : nil }
        .sensoryFeedback(trigger: grab?.id) { _, now in now == nil ? nil : .impact(weight: .light) }
    }

    private func show(_ i: Int, _ reader: ScrollViewProxy) { withAnimation(calm ? nil : Theme.ease) { reader.scrollTo(i) } }

    private var full: Double { max(Double(ids.count) * (48 + gap) - gap, 0) }
    private func overflows(_ space: Double) -> Bool { ids.count > 6 && full > space }

    /// 넘칠 때는 일곱째가 살짝 걸쳐 보여 더 있다는 것을 알린다.
    private func thumbWidth(_ space: Double) -> Double {
        let n = Double(max(ids.count, 1))
        let fit = overflows(space) ? (space - gap * 6) / 6.4 : (space - gap * (n - 1)) / n
        return max(min(48, fit), 1)
    }

    private func cards(_ width: Double, scrolls: Bool) -> some View {
        // 자리를 잡아 두는 빈 칸. 그 위에서 장면이 움직인다.
        HStack(spacing: gap) {
            ForEach(ids.indices, id: \.self) { i in Color.clear.frame(width: width, height: height).id(i) }
        }
        .overlay(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                ForEach(Array(ids.enumerated()), id: \.element) { i, id in placed(i, id, width) }
            }
        }
        .overlay {
            RowTouch(dragsAtOnce: !scrolls, onTap: { x in pick?(index(x, width)) }, onGrab: { x in lift(x, width) },
                     onDrag: { x in carry(x, width) }, onDrop: drop)
        }
    }

    private func placed(_ i: Int, _ id: String, _ width: Double) -> some View {
        let lifted: Bool = grab?.id == id
        let home: Double = Double(i) * (width + gap)
        let x: Double = lifted ? (grab?.x ?? home) : home
        let motion: Animation? = lifted || calm ? nil : Theme.ease
        return card(i, width: width)
            .scaleEffect(lifted ? 1.08 : 1)
            .offset(x: x)
            .animation(motion, value: i)
            .zIndex(lifted ? 1 : 0)
            .accessibilityElement()
            .accessibilityLabel(tr("{0}번째 장면", i + 1))
            .accessibilityAddTraits(i == selected ? .isSelected : [])
            .accessibilityAction { pick?(i) }
            .accessibilityActions {
                if i > 0 { Button(tr("{0}번째를 앞으로", i + 1)) { move(i, i - 1); done() } }
                if i < ids.count - 1 { Button(tr("{0}번째를 뒤로", i + 1)) { move(i, i + 1); done() } }
            }
    }

    // MARK: 손가락

    private func lift(_ x: Double, _ width: Double) {
        guard !ids.isEmpty else { return }
        let i = index(x, width), home = Double(i) * (width + gap)
        grab = Grab(id: ids[i], inset: x - home, x: home)
        if selected != i { pick?(i) }
    }

    private func carry(_ x: Double, _ width: Double) {
        guard let held = grab, let now = ids.firstIndex(of: held.id) else { return }
        let last = Double(ids.count - 1) * (width + gap)
        let left = min(max(x - held.inset, 0), last)
        grab?.x = left
        let to = index(left + width / 2, width)
        if to != now { move(now, to) }
    }

    private func drop() {
        guard grab != nil else { return }
        withAnimation(calm ? nil : Theme.ease) { grab = nil }
        done()
    }

    private func index(_ x: Double, _ width: Double) -> Int {
        let i = Int((x / (width + gap)).rounded(.down))
        return min(max(i, 0), max(ids.count - 1, 0))
    }

    private func card(_ i: Int, width: Double) -> some View {
        Color.clear.frame(width: width, height: height)
            .overlay { thumb(i).frame(width: 48, height: height) }
            .opacity(selected == nil || i == selected ? 1 : 0.6)
            .overlay(alignment: .bottomLeading) { Text("\(i + 1)").font(.footnote.weight(.semibold)).monospacedDigit().shadow(radius: 2).padding(4) }
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .clipShape(.rect(cornerRadius: 8))
            .overlay { if i == selected { RoundedRectangle(cornerRadius: 9).stroke(Theme.film, lineWidth: 2).padding(-2) } }
    }
}

/// 누르기, 잠깐 눌러 집기, 끌기를 받는다. 바로 밀면 바깥 스크롤이 가져가므로 넘기기와 섞이지 않는다.
private struct RowTouch: UIViewRepresentable {
    /// 넘길 것이 없으면 기다리지 않고 바로 끈다.
    let dragsAtOnce: Bool
    let onTap: (Double) -> Void
    let onGrab: (Double) -> Void
    let onDrag: (Double) -> Void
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

        private func follow(_ g: UIGestureRecognizer, from start: Double) {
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
            let x = g.location(in: scroll).x - scroll.contentOffset.x, zone = 36.0, width = scroll.bounds.width
            let push = x < zone ? (x - zone) / zone : x > width - zone ? (x - width + zone) / zone : 0
            let to = min(max(scroll.contentOffset.x + min(max(push, -1), 1) * 6, 0), max(scroll.contentSize.width - width, 0))
            guard push != 0, to != scroll.contentOffset.x else { return }
            scroll.contentOffset.x = to
            row.onDrag(g.location(in: v).x)
        }
    }
}
