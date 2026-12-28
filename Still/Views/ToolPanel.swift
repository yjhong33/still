import SwiftUI

struct ToolPanel: View {
    @Environment(AppModel.self) private var model
    @Binding var peek: Int?

    let film: FilmPlayer
    let togglePlay: () -> Void

    var body: some View {
        switch model.tool {
        case .edit: edit
        case .focus: focus
        case .preview: preview
        case .tone: tone
        }
    }

    private var edit: some View {
        VStack(spacing: 4) {
            CutPanel(peek: $peek)
            if let source = model.clips[model.shot.clip]?.size {
                ValueSlider(label: tr("확대"), value: Binding { model.shot.framing.zoom * 100 } set: { model.shot.zoomScene(to: $0 / 100, source: source) },
                            range: 100...400, text: "\(Int((model.shot.framing.zoom * 100).rounded()))%") { model.commit() }
                nudge { x, y in model.shot.moveScene(x: x, y: y, source: source) }
            }
        }
    }

    private var focus: some View {
        VStack(spacing: 4) {
            row(tr("모양")) { Segments(label: tr("모양"), options: Ratio.allCases.map { ($0, $0.rawValue) }, value: model.shot.focus.ratio) { model.shot.setRatio($0); model.commit() } }
            ValueSlider(label: tr("크기"), value: Binding { model.shot.focus.w * 100 } set: { model.shot.setFocusWidth($0 / 100) },
                        range: 24...96, text: "\(Int((model.shot.focus.w * 100).rounded()))%") { model.commit() }
            if let source = model.clips[model.shot.clip]?.size {
                let zoom = model.shot.focusZoom(source: source) * 100
                ValueSlider(label: tr("배율"), value: Binding { zoom } set: { model.shot.zoomFocus(to: $0 / 100, source: source) },
                            range: model.shot.focusZoomRange(source: source).lowerBound * 100...400, text: "\(Int(zoom.rounded()))%") { model.commit() }
            }
            nudge { x, y in model.shot.moveFocus(toX: model.shot.focus.cx + x, y: model.shot.focus.cy + y) }
        }
    }

    private var preview: some View {
        HStack {
            Text(tr("이 장면 {0} · 전체 {1}", seconds(model.shot.total), seconds(Timeline.total(model.shots)))).font(.subheadline).monospacedDigit().foregroundStyle(Theme.soft)
            Spacer()
            Button(film.isPlaying ? tr("멈추기") : tr("재생하기"), action: togglePlay).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.film).frame(minHeight: 48)
        }
    }

    private var tone: some View {
        VStack(spacing: 4) {
            row(tr("흑백")) { Segments(label: tr("흑백 톤"), options: [(Tone.plain, tr("기본")), (.deep, tr("진하게")), (.faded, tr("바랜"))], value: model.shot.tone) { model.shot.tone = $0; model.commit() } }
            row(tr("테두리")) { Segments(label: tr("테두리"), options: [(Border.thin, tr("얇게")), (.contact, tr("필름")), (.strip, tr("스트립")), (.none, tr("없음"))], value: model.shot.border) { model.shot.border = $0; model.commit() } }
            Button(tr("모든 장면에 같은 톤 쓰기")) { model.matchTone() }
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
        return row(tr("옮기기")) {
            HStack(spacing: 0) {
                IconButton("arrow.left", tr("왼쪽으로 조금")) { move(-0.01, 0); model.commit() }
                IconButton("arrow.right", tr("오른쪽으로 조금")) { move(0.01, 0); model.commit() }
                IconButton("arrow.up", tr("위로 조금")) { move(0, -up); model.commit() }
                IconButton("arrow.down", tr("아래로 조금")) { move(0, up); model.commit() }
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
                Segments(label: tr("손잡이"), options: [(Handle.start, tr("시작 {0}", seconds(model.shot.start))), (.stop, tr("멈춤 {0}", seconds(model.shot.end + 1)))], value: handle) { handle = $0; show() }
                IconButton("chevron.left", tr("한 프레임 앞으로")) { step(-1) }
                IconButton("chevron.right", tr("한 프레임 뒤로")) { step(1) }
            }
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
                        Color.clear.overlay { Image(decorative: im, scale: 1).resizable().scaledToFill() }.clipped().allowsHitTesting(false)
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
            .accessibilityLabel(h == .stop ? tr("멈추는 순간") : tr("시작"))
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
