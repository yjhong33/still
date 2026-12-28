import SwiftUI

struct EditorView: View {
    @Environment(AppModel.self) private var model
    @State private var film = FilmPlayer()
    @State private var peek: Int?
    @State private var building: Task<Void, Never>?

    var body: some View {
        if model.shots.isEmpty { Color.clear } else { content }
    }

    private var content: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                IconButton("chevron.left", "처음 화면으로") { model.screen = .home }
                Spacer()
                IconButton("arrow.uturn.backward", "실행 취소") { model.undo() }.disabled(!model.canUndo)
                IconButton("arrow.uturn.forward", "다시 실행") { model.redo() }.disabled(!model.canRedo)
                IconButton("arrow.counterclockwise", "이 장면 기본값으로") { model.resetSelected() }
                Spacer()
                Button("이어보기") { model.commit(); model.screen = .play }.buttonStyle(MainButton(compact: true)).padding(.trailing, 8)
            }
            .padding(.leading, 4)
            Preview(film: film, peek: peek, toggle: togglePlay)
                .frame(maxHeight: .infinity)
                .padding(.vertical, 8)
            SceneStrip()
            Divider().overlay(Theme.line)
            ScrollView {
                ToolPanel(peek: $peek).padding(.horizontal, 16).padding(.top, 4)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: 164)
            tools
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .onChange(of: model.shots) { stop() }
        .onChange(of: model.selected) { peek = nil; stop() }
        .onChange(of: model.tool) { peek = nil; stop() }
        .onDisappear { building?.cancel(); film.close() }
    }

    private var tools: some View {
        HStack(spacing: 0) {
            ForEach(Tool.allCases) { t in
                Button { model.tool = t } label: {
                    VStack(spacing: 4) {
                        Image(systemName: t.icon).font(.system(size: 19)).frame(height: 22)
                        Text(t.rawValue).font(.footnote).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .foregroundStyle(model.tool == t ? Theme.film : Theme.soft)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(model.tool == t ? .isSelected : [])
            }
        }
        .padding(.horizontal, 4)
    }

    private func stop() { building?.cancel(); building = nil; if film.isReady { film.clear() } }

    private func togglePlay() {
        if film.isReady { return film.isPlaying ? stop() : film.play() }
        guard building == nil else { return }
        peek = nil
        let shot = model.shot, clips = model.clips
        building = Task {
            defer { building = nil }
            guard let made = try? await Film.make([shot], clips: clips, size: CGSize(width: 720, height: 1280)) else {
                if !Task.isCancelled { model.say("미리보기를 만들지 못했어요") }
                return
            }
            guard !Task.isCancelled else { return }
            film.load(made.playerItem())
            film.play()
        }
    }
}

/// 큰 미리보기. 도구에 따라 직접 끌 수 있다.
private struct Preview: View {
    @Environment(AppModel.self) private var model
    let film: FilmPlayer
    let peek: Int?
    let toggle: () -> Void
    @State private var image: CGImage?
    @State private var origin: Shot?

    private struct Key: Equatable { let shot: Shot, tool: Tool, peek: Int? }
    private var canPlay: Bool { model.tool == .cut || model.tool == .tone }
    private var movable: Bool { model.clips[model.shot.clip].map { canPan(source: $0.size) } ?? false }

    var body: some View {
        GeometryReader { g in
            ZStack {
                Color.black
                if let image { Image(decorative: image, scale: 1).resizable() }
                if film.isReady { PlayerLayerView(player: film.player) }
                if model.tool == .crop { CropFrame(rect: model.shot.regionRect) }
            }
            .clipShape(.rect(cornerRadius: 12))
            .overlay(alignment: .bottom) {
                if canPlay && !film.isPlaying && peek == nil {
                    Image(systemName: "play.fill").font(.system(size: 18)).frame(width: 48, height: 48).background(.black.opacity(0.55), in: .circle).padding(10)
                }
            }
            .overlay(alignment: .bottom) {
                if let hint { Text(hint).font(.footnote).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 12).padding(.vertical, 6).background(.black.opacity(0.7), in: .capsule).padding(10) }
            }
            .contentShape(.rect)
            .onTapGesture { if canPlay { toggle() } }
            .gesture(drag(in: g.size), including: canPlay ? .subviews : .all)
        }
        .aspectRatio(9 / 16, contentMode: .fit)
        .task(id: Key(shot: model.shot, tool: model.tool, peek: peek)) { await draw() }
        .accessibilityElement()
        .accessibilityLabel("장면 미리보기")
        .accessibilityHint(canPlay ? "두 번 탭하면 재생하거나 멈춰요" : hint ?? "")
        .accessibilityAction { if canPlay { toggle() } }
    }

    private var hint: String? {
        if peek != nil { return peek == model.shot.end ? "여기서 멈추고 사진이 돼요" : "여기부터" }
        return switch model.tool {
        case .view: movable ? "좌우로 끌어 주세요" : nil
        case .crop: "끌어서 얼굴에 맞춰 주세요"
        case .place: "끌어서 옮길 수 있어요"
        default: nil
        }
    }

    private func draw() async {
        let shot = model.shot, tool = model.tool
        let source: CGImage? = if let peek, peek != shot.end { try? await model.clips[shot.clip]?.image(at: peek) } else { await model.capture(shot) }
        guard let source, !Task.isCancelled else { return }
        let withPrint = peek == nil && tool != .view && tool != .crop
        let made = await Task.detached(priority: .userInitiated) { Renderer.still(shot, capture: source, withPrint: withPrint) }.value
        if !Task.isCancelled, let made { image = made }
    }

    private func drag(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { v in
                let from = origin ?? model.shot
                if origin == nil { origin = from }
                let dx = v.translation.width / size.width, dy = v.translation.height / size.height
                switch model.tool {
                case .view:
                    guard movable, let s = model.clips[from.clip]?.size else { return }
                    let spare = coverRect(source: s, canvas: size, pan: 0).width / size.width - 1
                    model.shot.pan = min(max(from.pan - dx / spare, 0), 1)
                case .crop: model.shot.moveRegion(toX: from.region.cx + dx, y: from.region.cy + dy)
                case .place: model.shot.movePrint(toX: from.placement.dx + dx, y: from.placement.dy + dy, snapping: true)
                default: break
                }
            }
            .onEnded { _ in origin = nil; model.commit() }
    }
}

/// 사진에 담을 곳만 밝게 보인다.
private struct CropFrame: View {
    let rect: CGRect
    var body: some View {
        GeometryReader { g in
            let r = CGRect(x: rect.minX * g.size.width, y: rect.minY * g.size.height, width: rect.width * g.size.width, height: rect.height * g.size.height)
            Path { p in p.addRect(CGRect(origin: .zero, size: g.size)); p.addRect(r) }
                .fill(Color.black.opacity(0.62), style: FillStyle(eoFill: true))
            Path(r).stroke(Theme.ink, lineWidth: 1)
            Path { p in
                let l = min(r.width, r.height) * 0.12
                for (x, y, u, v) in [(r.minX, r.minY, 1.0, 1.0), (r.maxX, r.minY, -1, 1), (r.minX, r.maxY, 1, -1), (r.maxX, r.maxY, -1, -1)] {
                    p.move(to: CGPoint(x: x + u * l, y: y))
                    p.addLine(to: CGPoint(x: x, y: y))
                    p.addLine(to: CGPoint(x: x, y: y + v * l))
                }
            }
            .stroke(Theme.ink, lineWidth: 3.5)
        }
        .allowsHitTesting(false)
    }
}

private struct SceneStrip: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        HStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(model.shots.enumerated()), id: \.element.id) { i, s in
                        Button { model.selected = i } label: { SceneThumb(shot: s, number: i + 1, isSelected: i == model.selected) }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(i + 1)번째 장면")
                            .accessibilityAddTraits(i == model.selected ? .isSelected : [])
                    }
                    if model.shots.count < AppModel.limit {
                        Button { model.pick(appending: true) } label: { Image(systemName: "plus").frame(width: 48, height: 56).background(Theme.face, in: .rect(cornerRadius: 8)) }
                            .buttonStyle(.plain).accessibilityLabel("장면 추가")
                    }
                }
                .padding(4)
            }
            IconButton("arrow.left", "장면을 앞으로") { model.move(by: -1) }.disabled(model.selected == 0)
            IconButton("arrow.right", "장면을 뒤로") { model.move(by: 1) }.disabled(model.selected >= model.shots.count - 1)
            IconButton("trash", "장면 빼기") { model.removeSelected() }.disabled(model.shots.count < 2)
        }
        .padding(.leading, 12).padding(.trailing, 4)
        .frame(height: 68)
    }
}

private struct SceneThumb: View {
    @Environment(AppModel.self) private var model
    let shot: Shot, number: Int, isSelected: Bool
    @State private var image: CGImage?
    var body: some View {
        Theme.face
            .overlay { if let image { Image(decorative: image, scale: 1).resizable().scaledToFill() } }
            .frame(width: 48, height: 56)
            .opacity(isSelected ? 1 : 0.6)
            .overlay(alignment: .bottomLeading) { Text("\(number)").font(.footnote.weight(.semibold)).shadow(radius: 2).padding(4) }
            .clipShape(.rect(cornerRadius: 8))
            .overlay { if isSelected { RoundedRectangle(cornerRadius: 9).stroke(Theme.film, lineWidth: 2).padding(-2) } }
            .task(id: shot.clip) { image = await model.clips[shot.clip]?.thumbnails(1).first }
    }
}
