import SwiftUI

struct ToolPanel: View {
    @Environment(AppModel.self) private var model
    @Binding var peek: Int?

    var body: some View {
        switch model.tool {
        case .cut: CutPanel(peek: $peek)
        case .view: view
        case .crop: crop
        case .place: place
        case .tone: tone
        }
    }

    private func percent(_ path: WritableKeyPath<Shot, Double>) -> Binding<Double> {
        Binding { model.shot[keyPath: path] * 100 } set: { model.shot[keyPath: path] = $0 / 100 }
    }

    @ViewBuilder private var view: some View {
        if let c = model.clips[model.shot.clip], canPan(source: c.size) {
            VStack(alignment: .leading, spacing: 4) {
                ValueSlider(label: "좌우", value: percent(\.pan), range: 0...100, text: "\(Int((model.shot.pan * 100).rounded()))%") { model.commit() }
                Text("세로 영상에 담을 부분이에요.").font(.subheadline).foregroundStyle(Theme.soft)
            }
        } else {
            Text("세로 화면에 꼭 맞는 영상이라 옮길 곳이 없어요.").font(.subheadline).foregroundStyle(Theme.soft).frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        }
    }

    private var crop: some View {
        VStack(spacing: 4) {
            row("비율") { Segments(label: "비율", options: Ratio.allCases.map { ($0, $0.rawValue) }, value: model.shot.region.ratio) { model.shot.region.ratio = $0; model.commit() } }
            ValueSlider(label: "범위", value: percent(\.region.w), range: 30...96, text: "\(Int((model.shot.region.w * 100).rounded()))%") { model.commit() }
            nudge { x, y in model.shot.moveRegion(toX: model.shot.region.cx + x, y: model.shot.region.cy + y) }
        }
    }

    private var place: some View {
        VStack(spacing: 4) {
            ValueSlider(label: "크기", value: percent(\.placement.scale), range: 70...100, text: "\(Int((model.shot.placement.scale * 100).rounded()))%") { model.commit() }
            nudge { x, y in model.shot.movePrint(toX: model.shot.placement.dx + x, y: model.shot.placement.dy + y, snapping: false) }
            HStack {
                Button(model.shot.placement.isMoved ? "원래 위치에 맞추기" : "원래 위치에 있어요") { model.shot.movePrint(toX: 0, y: 0, snapping: false); model.commit() }
                    .foregroundStyle(model.shot.placement.isMoved ? Theme.film : Theme.soft).disabled(!model.shot.placement.isMoved)
                Spacer()
                Toggle("살짝 줄며 등장", isOn: Binding { model.shot.placement.settle } set: { model.shot.placement.settle = $0; model.commit() }).toggleStyle(.button)
            }
            .font(.subheadline).frame(minHeight: 48)
        }
    }

    private var tone: some View {
        VStack(spacing: 4) {
            row("흑백") { Segments(label: "흑백 톤", options: [(Tone.plain, "기본"), (.deep, "진하게"), (.faded, "바랜")], value: model.shot.tone) { model.shot.tone = $0; model.commit() } }
            row("테두리") { Segments(label: "테두리", options: [(Border.thin, "얇게"), (.contact, "필름"), (.strip, "스트립"), (.none, "없음")], value: model.shot.border) { model.shot.border = $0; model.commit() } }
            Button("모든 장면에 같은 톤 쓰기") { model.matchTone() }
                .font(.subheadline).foregroundStyle(model.shots.count > 1 ? Theme.film : Theme.soft).disabled(model.shots.count < 2)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        }
    }

    private func row(_ label: String, @ViewBuilder content: () -> some View) -> some View {
        HStack(spacing: 12) { Text(label).font(.subheadline).foregroundStyle(Theme.soft).frame(minWidth: 40, alignment: .leading); content() }.frame(minHeight: 48)
    }

    /// 끌기 대신 쓰는 버튼. 한 번에 화면 폭의 1%씩 옮긴다.
    private func nudge(_ move: @escaping (Double, Double) -> Void) -> some View {
        let up = 0.01 * 9 / 16
        return row("옮기기") {
            HStack(spacing: 0) {
                IconButton("arrow.left", "왼쪽으로 조금") { move(-0.01, 0); model.commit() }
                IconButton("arrow.right", "오른쪽으로 조금") { move(0.01, 0); model.commit() }
                IconButton("arrow.up", "위로 조금") { move(0, -up); model.commit() }
                IconButton("arrow.down", "아래로 조금") { move(0, up); model.commit() }
                Spacer(minLength: 0)
            }
        }
    }
}

/// 시작과 멈춤을 고른다. 멈춘 프레임이 그대로 사진이 된다.
private struct CutPanel: View {
    enum Handle { case start, stop }
    @Environment(AppModel.self) private var model
    @Binding var peek: Int?
    @State private var handle = Handle.stop
    @State private var dragging: Handle?
    @State private var thumbs: [CGImage] = []

    private let inset = 14.0

    var body: some View {
        VStack(spacing: 4) {
            strip.frame(height: 52)
            HStack(spacing: 4) {
                Segments(label: "손잡이", options: [(Handle.start, "시작 \(seconds(model.shot.start))"), (.stop, "멈춤 \(seconds(model.shot.end + 1))")], value: handle) { handle = $0; show() }
                IconButton("chevron.left", "한 프레임 앞으로") { step(-1) }
                IconButton("chevron.right", "한 프레임 뒤로") { step(1) }
            }
            ValueSlider(label: "정지", value: Binding { Double(model.shot.hold) } set: { model.shot.hold = Int($0) },
                        range: Double(Shot.holdRange.lowerBound)...Double(Shot.holdRange.upperBound), step: 3, text: seconds(model.shot.hold)) { model.commit() }
        }
        .task(id: model.shot.clip) { thumbs = await model.clips[model.shot.clip]?.thumbnails(9) ?? [] }
    }

    private var strip: some View {
        GeometryReader { g in
            let span = g.size.width - inset * 2, last = Double(model.shot.frames - 1)
            let a = inset + Double(model.shot.start) / last * span, b = inset + Double(model.shot.end) / last * span
            ZStack(alignment: .topLeading) {
                HStack(spacing: 0) {
                    ForEach(Array(thumbs.enumerated()), id: \.offset) { _, im in
                        Color.clear.overlay { Image(decorative: im, scale: 1).resizable().scaledToFill() }.clipped()
                    }
                }
                .background(Theme.face).clipShape(.rect(cornerRadius: 8))
                Theme.background.opacity(0.76).frame(width: max(a, 0))
                Theme.background.opacity(0.76).frame(width: max(g.size.width - b, 0)).offset(x: b)
                Rectangle().strokeBorder(Theme.ink, lineWidth: 2).frame(width: max(b - a, 0)).offset(x: a)
                bar(.start, at: a, height: g.size.height)
                bar(.stop, at: b, height: g.size.height)
            }
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in
                    let f = Int((min(max((v.location.x - inset) / span, 0), 1) * last).rounded())
                    if dragging == nil {
                        dragging = abs(v.startLocation.x - a) < abs(v.startLocation.x - b) ? .start : .stop
                        handle = dragging!
                    }
                    if abs(v.translation.width) > 2 { set(f) }
                    show()
                }
                .onEnded { _ in dragging = nil; model.commit() })
        }
    }

    private func bar(_ h: Handle, at x: Double, height: Double) -> some View {
        RoundedRectangle(cornerRadius: 3).fill(h == .stop ? Theme.film : Theme.ink)
            .frame(width: h == handle ? 10 : 7, height: height)
            .frame(width: 48).offset(x: x - 24)
            .accessibilityElement()
            .accessibilityLabel(h == .stop ? "멈추는 순간" : "시작")
            .accessibilityValue(seconds(h == .stop ? model.shot.end + 1 : model.shot.start))
            .accessibilityAdjustableAction { d in handle = h; step(d == .increment ? 1 : -1) }
    }

    private func set(_ f: Int) { if handle == .stop { model.shot.setEnd(f) } else { model.shot.setStart(f) } }
    private func show() { peek = handle == .stop ? model.shot.end : model.shot.start }
    private func step(_ d: Int) {
        set((handle == .stop ? model.shot.end : model.shot.start) + d)
        show()
        model.commit()
    }
}
