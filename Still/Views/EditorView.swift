import SwiftUI

struct EditorView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var film = FilmPlayer()
    @State private var peek: Int?
    @State private var building: Task<Void, Never>?

    var body: some View {
        if model.shots.isEmpty { Color.clear } else { content }
    }

    private var content: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                IconButton("chevron.left", tr("처음 화면으로")) { model.screen = .home }
                Spacer()
                IconButton("arrow.uturn.backward", tr("실행 취소")) { model.undo() }.disabled(!model.canUndo)
                IconButton("arrow.uturn.forward", tr("다시 실행")) { model.redo() }.disabled(!model.canRedo)
                IconButton("arrow.counterclockwise", tr("이 장면 기본값으로")) { model.resetSelected() }
                Spacer()
                Button(tr("저장")) { model.commit(); model.screen = .play }.buttonStyle(MainButton(compact: true)).padding(.trailing, 8)
            }
            .padding(.leading, 4)
            Preview(film: film, peek: peek, toggle: togglePlay, stop: stop)
                .frame(maxHeight: .infinity)
                .padding(.vertical, 8)
            SceneStrip()
            Divider().overlay(Theme.line)
            ScrollView {
                ToolPanel(peek: $peek, film: film, togglePlay: togglePlay).padding(.horizontal, 16).padding(.top, 4)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: model.tool == .preview ? 60 : 164)
            tools
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .onChange(of: model.shots) { stop(); playIfPreviewing() }
        .onChange(of: model.selected) { peek = nil; stop(); playIfPreviewing() }
        .onChange(of: model.tool) { peek = nil; stop(); playIfPreviewing() }
        .onChange(of: film.failed) { _, failed in if failed { stop(); model.say(tr("미리보기를 만들지 못했어요")) } }
        .onDisappear { building?.cancel(); film.close() }
    }

    private var tools: some View {
        HStack(spacing: 0) {
            ForEach(Tool.allCases) { t in
                Button { model.tool = t } label: {
                    VStack(spacing: 4) {
                        Image(systemName: t.icon).font(.system(size: 19)).frame(height: 22)
                        Text(t.name).font(.footnote).lineLimit(1).minimumScaleFactor(0.7)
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

    private func playIfPreviewing() { if model.tool == .preview && !calm { togglePlay() } }

    private func togglePlay() {
        if film.isReady { return film.isPlaying ? stop() : film.play() }
        guard building == nil else { return }
        peek = nil
        let shot = model.shot, clips = model.clips
        building = Task {
            defer { if !Task.isCancelled { building = nil } }
            guard let made = try? await Film.make([shot], clips: clips, size: CGSize(width: 720, height: 1280)) else {
                if !Task.isCancelled { model.say(tr("미리보기를 만들지 못했어요")) }
                return
            }
            guard !Task.isCancelled else { return }
            film.load(made.playerItem())
            film.play()
        }
    }
}

/// 큰 미리보기. 편집에서는 화면 전체를, 포커스에서는 사각형을 끌고 벌려 맞춘다.
private struct Preview: View {
    @Environment(AppModel.self) private var model
    let film: FilmPlayer
    let peek: Int?
    let toggle: () -> Void
    let stop: () -> Void
    @State private var source: Source?
    @State private var printed: Printed?
    @State private var origin: Shot?
    @State private var corner: Corner?
    @AppStorage("knowsEditTouch") private var knowsEdit = false
    @AppStorage("knowsFocusTouch") private var knowsFocus = false

    private struct Source { let image: CGImage, shot: Shot }
    private struct Printed { let image: CGImage, shot: Shot }
    private struct Key: Equatable { let shot: Shot, tool: Tool, peek: Int?, moving: Bool }

    /// 포커스에서는 사각형만 다룬다. 살짝 건드린 손가락이 재생으로 이어지지 않게 한다.
    private var playable: Bool { model.tool != .focus }
    private var touchable: Bool { model.tool == .edit || model.tool == .focus }
    private var shot: Shot { model.shot }

    /// 완성본과 같은 그림. 톤만 바뀐 동안에는 앞의 그림을 두어 깜빡이지 않게 한다.
    private var finished: CGImage? {
        guard let printed, model.tool != .focus, peek == nil, origin == nil else { return nil }
        var same = printed.shot
        same.tone = shot.tone
        same.border = shot.border
        return same == shot ? printed.image : nil
    }

    var body: some View {
        GeometryReader { g in
            ZStack {
                Color.black
                if let source {
                    LiveScene(image: source.image, shot: source.shot.clip == shot.clip ? shot : source.shot,
                              showsPrint: peek == nil, isFocusing: model.tool == .focus, corner: corner)
                }
                if let finished { Image(decorative: finished, scale: 1).resizable() }
                if film.isReady { PlayerLayerView(player: film.player) }
            }
            .clipShape(.rect(cornerRadius: 12))
            // 잘려서 안 보이는 사진도 터치는 막는다. 확대한 사진이 위쪽 버튼을 덮지 않게 한다.
            .allowsHitTesting(false)
            .overlay(alignment: .bottom) {
                if origin == nil {
                    VStack(spacing: 8) {
                        if let hint, !film.isReady {
                            Text(hint).font(.footnote).dynamicTypeSize(...DynamicTypeSize.xLarge).lineLimit(2).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 12).padding(.vertical, 6).background(.black.opacity(0.7), in: .rect(cornerRadius: 14))
                        }
                        if playable && !film.isPlaying && peek == nil {
                            Image(systemName: "play.fill").font(.system(size: 18)).frame(width: 48, height: 48).background(.black.opacity(0.55), in: .circle)
                        }
                    }
                    .padding(10)
                    .allowsHitTesting(false)
                }
            }
            .overlay {
                TouchPad(movesWhilePinching: model.tool == .edit, onStart: { start(at: $0, in: g.size) }, onMove: { move($0, in: g.size) }, onEnd: end, onTap: { if playable { toggle() } })
            }
        }
        .aspectRatio(9 / 16, contentMode: .fit)
        .task(id: Key(shot: shot, tool: model.tool, peek: peek, moving: origin != nil)) { await draw() }
        .accessibilityElement()
        .accessibilityLabel(tr("장면 미리보기"))
        .accessibilityValue(film.isPlaying ? tr("재생 중") : "")
        .accessibilityHint(playable ? tr("두 번 탭하면 재생하거나 멈춰요") : "")
        .accessibilityAction { if playable { toggle() } }
    }

    private var hint: String? {
        if peek != nil { return peek == shot.end ? tr("여기서 멈추고 사진이 돼요") : tr("여기부터") }
        return switch model.tool {
        case .edit: knowsEdit ? nil : tr("끌어서 이동, 벌려서 확대")
        case .focus: knowsFocus ? nil : tr("모서리로 크기, 두 손가락으로 배율")
        default: nil
        }
    }

    private func draw() async {
        let shot = shot
        let raw: CGImage? = if let peek { try? await model.clips[shot.clip]?.glance(at: peek) } else { await model.capture(shot) }
        guard let raw, !Task.isCancelled else { return }
        source = Source(image: raw, shot: shot)
        // 끄는 동안에는 겹쳐 그린 화면만 움직이고, 손을 떼면 완성본과 같은 그림으로 바꾼다.
        guard peek == nil, origin == nil, model.tool != .focus else { return }
        // 막대를 미는 동안 값마다 새로 그리면 일이 쌓여 재생과 저장까지 늦어진다. 잠시 멈췄을 때만 그린다.
        try? await Task.sleep(for: .milliseconds(80))
        guard !Task.isCancelled else { return }
        let made = await Task.detached(priority: .userInitiated) { Renderer.still(shot, capture: raw, withPrint: true) }.value
        if !Task.isCancelled, let made { printed = Printed(image: made, shot: shot) }
    }

    // MARK: 손가락

    private func start(at p: CGPoint, in size: CGSize) {
        guard touchable else { return }
        stop()
        origin = shot
        corner = model.tool == .focus ? shot.corner(at: p, in: size) : nil
    }

    private func move(_ m: TouchPad.Move, in size: CGSize) {
        guard var s = origin else { return }
        let x = m.x / size.width, y = m.y / size.height
        guard let raw = model.clips[s.clip]?.size else { return }
        if model.tool == .edit {
            s.zoomScene(to: s.framing.zoom * m.scale, source: raw)
            s.moveScene(x: x, y: y, source: raw)
        } else {
            if m.pinched { corner = nil }
            if let corner { s.dragCorner(corner, x: x, y: y) } else {
                if m.pinched { s.zoomFocus(to: s.focusZoom(source: raw) * m.scale, source: raw) }
                s.moveFocus(toX: s.focus.cx + x, y: s.focus.cy + y)
            }
        }
        model.shot = s
    }

    private func end() {
        guard origin != nil else { return }
        if model.tool == .edit { knowsEdit = true } else { knowsFocus = true }
        origin = nil
        corner = nil
        model.commit()
    }
}

/// 멈춘 프레임 한 장을 옮기고 키워 바로 보여 준다. 새로 그리지 않아 손가락을 그대로 따라온다.
private struct LiveScene: View {
    let image: CGImage, shot: Shot, showsPrint: Bool, isFocusing: Bool, corner: Corner?

    var body: some View {
        GeometryReader { g in
            let size = g.size
            let raw = CGSize(width: image.width, height: image.height)
            let r = coverRect(source: raw, canvas: size, framing: shot.framing)
            let f = scaled(shot.focusRect, size), c = scaled(shot.contentRect(source: raw), size), k = f.width / c.width
            ZStack(alignment: .topLeading) {
                picture(r)
                if isFocusing { Color.black.opacity(0.55) }
                if showsPrint {
                    Color.clear.frame(width: f.width, height: f.height)
                        .overlay(alignment: .topLeading) {
                            picture(CGRect(x: (r.minX - c.minX) * k, y: (r.minY - c.minY) * k, width: r.width * k, height: r.height * k))
                        }
                        .clipped()
                        .grayscale(1)
                        .offset(x: f.minX, y: f.minY)
                }
                if isFocusing { handles(f) }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .clipped()
        }
    }

    private func scaled(_ r: CGRect, _ s: CGSize) -> CGRect { CGRect(x: r.minX * s.width, y: r.minY * s.height, width: r.width * s.width, height: r.height * s.height) }

    private func picture(_ r: CGRect) -> some View {
        Image(decorative: image, scale: 1).resizable().frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY)
    }

    @ViewBuilder private func handles(_ r: CGRect) -> some View {
        Path(r).stroke(Theme.ink, lineWidth: 1)
        ForEach(Corner.allCases, id: \.self) { c in
            Path { p in
                let l = min(r.width, r.height) * 0.14, x = c.x > 0 ? r.maxX : r.minX, y = c.y > 0 ? r.maxY : r.minY
                p.move(to: CGPoint(x: x - c.x * l, y: y))
                p.addLine(to: CGPoint(x: x, y: y))
                p.addLine(to: CGPoint(x: x, y: y - c.y * l))
            }
            .stroke(corner == c ? Theme.film : Theme.ink, style: StrokeStyle(lineWidth: corner == c ? 6 : 4, lineCap: .round, lineJoin: .round))
        }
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
                            .accessibilityLabel(tr("{0}번째 장면", i + 1))
                            .accessibilityAddTraits(i == model.selected ? .isSelected : [])
                    }
                    if model.shots.count < AppModel.limit {
                        Button { model.pick(appending: true) } label: { Image(systemName: "plus").frame(width: 48, height: 56).background(Theme.face, in: .rect(cornerRadius: 8)) }
                            .buttonStyle(.plain).accessibilityLabel(tr("장면 추가"))
                    }
                }
                .padding(4)
            }
            IconButton("arrow.left", tr("장면을 앞으로")) { model.move(by: -1) }.disabled(model.selected == 0)
            IconButton("arrow.right", tr("장면을 뒤로")) { model.move(by: 1) }.disabled(model.selected >= model.shots.count - 1)
            IconButton("trash", tr("장면 빼기")) { model.removeSelected() }.disabled(model.shots.count < 2)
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
            .overlay { if let image { Image(decorative: image, scale: 1).resizable().scaledToFill().allowsHitTesting(false) } }
            .frame(width: 48, height: 56)
            .opacity(isSelected ? 1 : 0.6)
            .overlay(alignment: .bottomLeading) { Text("\(number)").font(.footnote.weight(.semibold)).shadow(radius: 2).padding(4) }
            .clipShape(.rect(cornerRadius: 8))
            .overlay { if isSelected { RoundedRectangle(cornerRadius: 9).stroke(Theme.film, lineWidth: 2).padding(-2) } }
            .contentShape(.rect)
            .task(id: shot.clip) { image = await model.clips[shot.clip]?.thumbnails(1).first }
    }
}
