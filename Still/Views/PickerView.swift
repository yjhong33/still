import Photos
import PhotosUI
import SwiftUI

struct PickerView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL
    @State private var picks: [PHAsset] = []
    @State private var usesSystemPicker = false
    @State private var showsAlbums = false

    private var library: Library { model.library }
    private var back: Screen { model.isAppending ? .edit : .home }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text(model.isAppending ? tr("장면 추가") : tr("Live Photo 고르기")).font(.headline).accessibilityAddTraits(.isHeader)
                HStack { IconButton("chevron.left", tr("뒤로")) { model.screen = back }; Spacer() }
            }
            .padding(.horizontal, 4)
            if library.canRead { browser } else if library.status == .notDetermined { Spacer() } else { denied }
        }
        .task { await library.start() }
        .onChange(of: phase) { _, now in if now == .active { Task { await library.refreshStatus() } } }
        .sheet(isPresented: $usesSystemPicker) {
            SystemPicker(limit: model.room) { items in usesSystemPicker = false; model.add(items.map { .item($0) }) }.ignoresSafeArea()
        }
    }

    // MARK: 보관함

    @ViewBuilder private var browser: some View {
        @Bindable var library = model.library
        HStack(spacing: 0) {
            Button { showsAlbums = true } label: {
                HStack(spacing: 6) {
                    Text(library.album?.title ?? tr("앨범")).font(.headline).lineLimit(1)
                    Image(systemName: "chevron.down").font(.footnote.weight(.semibold))
                }
                .padding(.horizontal, 12).frame(minHeight: 48).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("앨범 {0}", library.album?.title ?? "")).accessibilityHint(tr("다른 앨범을 골라요"))
            Spacer()
            Toggle(isOn: $library.onlyLive) { Label(tr("Live만"), systemImage: "livephoto").font(.subheadline).frame(minHeight: 36) }
                .toggleStyle(.button).padding(.trailing, 12)
        }
        .padding(.leading, 4)
        .sheet(isPresented: $showsAlbums) { AlbumList { showsAlbums = false }.presentationDetents([.medium, .large]) }
        if library.status == .limited {
            HStack {
                Text(tr("허용한 사진만 보여요")).font(.subheadline).foregroundStyle(Theme.soft)
                Spacer()
                Button(tr("사진 더 고르기")) { presentLimited() }.font(.subheadline).foregroundStyle(Theme.film).frame(minHeight: 48)
            }
            .padding(.horizontal, 16)
        }
        if library.count == 0 && !library.isLoading { empty } else { grid }
        tray
    }

    private var grid: some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 3), spacing: 4) {
                ForEach(0..<library.count, id: \.self) { i in
                    if let asset = library.asset(at: i) { cell(asset).id(asset.localIdentifier) }
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
        }
        .id(library.album?.id)
    }

    private func cell(_ asset: PHAsset) -> some View {
        let live = asset.mediaSubtypes.contains(.photoLive)
        let order = picks.firstIndex { $0.localIdentifier == asset.localIdentifier }.map { $0 + 1 }
        let kind = live ? "Live Photo" : asset.mediaType == .video ? tr("영상") : tr("사진")
        return Button { tap(asset, live: live) } label: {
            AssetThumb(asset: asset, images: library.images)
                .opacity(live ? 1 : 0.32)
                .overlay(alignment: .topLeading) {
                    if live { Image(systemName: "livephoto").font(.footnote).shadow(radius: 2).padding(6) }
                }
                .overlay(alignment: .bottom) { if !live { Text(kind).font(.footnote).padding(6) } }
                .overlay(alignment: .topTrailing) {
                    if live {
                        Text(order.map(String.init) ?? " ").font(.footnote.weight(.semibold)).monospacedDigit()
                            .foregroundStyle(Theme.background).frame(width: 26, height: 26)
                            .background(order == nil ? Color.black.opacity(0.25) : Theme.film, in: .circle)
                            .overlay { if order == nil { Circle().stroke(.white.opacity(0.9), lineWidth: 1.5) } }
                            .padding(6)
                    }
                }
                .overlay { if order != nil { RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.film, lineWidth: 3) } }
                .clipShape(.rect(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label(asset, kind: kind))
        .accessibilityValue(order.map { tr("{0}번째로 고름", $0) } ?? "")
        .accessibilityAddTraits(order == nil ? [] : .isSelected)
    }

    private func tap(_ asset: PHAsset, live: Bool) {
        guard live else { return model.say(tr("움직임이 있는 Live Photo만 쓸 수 있어요")) }
        if let i = picks.firstIndex(where: { $0.localIdentifier == asset.localIdentifier }) { picks.remove(at: i) }
        else if picks.count >= model.room { model.say(tr("장면은 {0}개까지 이을 수 있어요", AppModel.limit)) }
        else { picks.append(asset) }
    }

    /// 고른 순서. 끌어서 바꾼다.
    private var tray: some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider().overlay(Theme.line)
            Text(picks.isEmpty ? tr("이어 붙일 순서대로 눌러 주세요") : picks.count > 1 ? tr("끌어서 순서를 바꿔요") : tr("이 순서대로 이어져요")).font(.subheadline).foregroundStyle(Theme.soft).padding(.horizontal, 16)
            OrderRow(ids: picks.map(\.localIdentifier)) { i in
                AssetThumb(asset: picks[i], images: library.images)
            } move: { picks.shift(from: $0, to: $1) }
                .padding(.horizontal, 16)
            Button(picks.isEmpty ? tr("Live Photo를 골라 주세요") : model.isAppending ? tr("{0}개 추가하기", picks.count) : tr("{0}개 이어 붙이기", picks.count)) { model.add(picks.map { .asset($0) }) }
                .buttonStyle(MainButton()).disabled(picks.isEmpty).padding(.horizontal, 16).padding(.bottom, 8)
        }
    }

    // MARK: 비었거나 막혔을 때

    private var empty: some View {
        VStack(spacing: 8) {
            Spacer()
            Text(library.onlyLive ? tr("Live Photo가 없어요") : tr("사진이 없어요")).font(.headline)
            Text(library.onlyLive ? tr("카메라 앱에서 Live를 켜고 찍은 사진이 여기에 나와요.") : tr("사진을 찍으면 여기에 나와요."))
                .font(.subheadline).foregroundStyle(Theme.soft).multilineTextAlignment(.center)
            Spacer()
        }
        .padding(.horizontal, 32).frame(maxWidth: .infinity)
    }

    private var denied: some View {
        VStack(spacing: 8) {
            Spacer()
            Text(tr("사진 접근이 꺼져 있어요")).font(.headline)
            Text(tr("허용하지 않아도 iPhone 기본 선택기로 Live Photo를 고를 수 있어요.")).font(.subheadline).foregroundStyle(Theme.soft).multilineTextAlignment(.center)
            Spacer()
            Button(tr("기본 선택기로 고르기")) { usesSystemPicker = true }.buttonStyle(MainButton())
            Button(tr("설정에서 허용하기")) { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }.buttonStyle(QuietButton())
        }
        .padding(.horizontal, 16)
    }

    private func presentLimited() {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        guard let top = scene?.keyWindow?.rootViewController else { return }
        PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: top)
    }

    private func label(_ a: PHAsset, kind: String) -> String {
        guard let d = a.creationDate else { return kind }
        return kind + ", " + d.formatted(Date.FormatStyle(date: .long, time: .shortened).locale(Language.locale))
    }
}

/// 고른 장면을 끌어서 순서를 바꾼다. 열 개까지 한 줄에 다 보여 옆으로 넘길 일이 없다.
struct OrderRow<Thumb: View>: View {
    struct Grab: Equatable { let id: String, x: Double }
    @Environment(\.accessibilityReduceMotion) private var calm
    let ids: [String]
    let thumb: (Int) -> Thumb
    let move: (Int, Int) -> Void
    /// 손을 떼거나 시스템이 끊어도 저절로 비워진다.
    @GestureState(resetTransaction: Transaction(animation: Theme.ease)) private var grab: Grab?
    private let gap = 6.0

    init(ids: [String], @ViewBuilder thumb: @escaping (Int) -> Thumb, move: @escaping (Int, Int) -> Void) {
        self.ids = ids
        self.thumb = thumb
        self.move = move
    }

    var body: some View {
        GeometryReader { g in
            let n = Double(max(ids.count, 1)), width = min(48, (g.size.width - gap * (n - 1)) / n), slot = width + gap
            ZStack(alignment: .topLeading) {
                ForEach(Array(ids.enumerated()), id: \.element) { i, id in
                    let lifted = grab?.id == id
                    card(i, width: width)
                        .scaleEffect(lifted ? 1.08 : 1)
                        .shadow(color: .black.opacity(lifted ? 0.5 : 0), radius: 8, y: 4)
                        .offset(x: lifted ? grab?.x ?? 0 : Double(i) * slot)
                        .animation(lifted || calm ? nil : Theme.ease, value: i)
                        .zIndex(lifted ? 1 : 0)
                        .gesture(DragGesture(minimumDistance: 3, coordinateSpace: .named("order"))
                            .updating($grab) { v, state, _ in state = Grab(id: id, x: left(v, slot)) }
                            .onChanged { v in
                                guard let now = ids.firstIndex(of: id) else { return }
                                let to = min(max(Int(((left(v, slot) + width / 2) / slot).rounded(.down)), 0), ids.count - 1)
                                if to != now { move(now, to) }
                            })
                        .accessibilityElement()
                        .accessibilityLabel(tr("{0}번째 장면", i + 1))
                        .accessibilityActions {
                            if i > 0 { Button(tr("{0}번째를 앞으로", i + 1)) { move(i, i - 1) } }
                            if i < ids.count - 1 { Button(tr("{0}번째를 뒤로", i + 1)) { move(i, i + 1) } }
                        }
                }
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
            .coordinateSpace(.named("order"))
        }
        .frame(height: 64)
        .sensoryFeedback(trigger: ids) { old, new in old.count == new.count ? .selection : nil }
    }

    /// 끌고 있는 장면의 왼쪽 끝. 집은 자리는 움직이기 시작한 위치로 안다.
    private func left(_ v: DragGesture.Value, _ slot: Double) -> Double { (v.startLocation.x / slot).rounded(.down) * slot + v.translation.width }

    private func card(_ i: Int, width: Double) -> some View {
        Color.clear.frame(width: width, height: 64)
            .overlay { thumb(i).frame(width: 48, height: 64) }
            .overlay(alignment: .bottomLeading) { Text("\(i + 1)").font(.footnote.weight(.semibold)).monospacedDigit().shadow(radius: 2).padding(4) }
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .clipShape(.rect(cornerRadius: 8))
            .contentShape(.rect)
    }
}

/// iPhone 사진 앱에 있는 앨범 목록
struct AlbumList: View {
    @Environment(AppModel.self) private var model
    let close: () -> Void
    private var library: Library { model.library }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text(tr("앨범")).font(.headline).accessibilityAddTraits(.isHeader)
                HStack { Spacer(); IconButton("xmark", tr("닫기"), action: close) }
            }
            .padding(.top, 8).padding(.horizontal, 4)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(library.albums) { album in
                        Button { library.open(album); close() } label: { row(album) }
                            .buttonStyle(.plain)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(tr("{0}, {1}개", album.title, album.count))
                            .accessibilityAddTraits(album.id == library.album?.id ? [.isButton, .isSelected] : .isButton)
                    }
                    if library.onlyLive {
                        Text(tr("Live Photo가 있는 앨범만 보여요")).font(.footnote).foregroundStyle(Theme.soft).padding(.vertical, 16)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .foregroundStyle(Theme.ink)
        .background(Theme.face.ignoresSafeArea())
    }

    private func row(_ album: Library.Album) -> some View {
        HStack(spacing: 12) {
            Group { if let cover = album.cover { AssetThumb(asset: cover, images: library.images) } else { Theme.raised } }
                .frame(width: 48, height: 64).clipShape(.rect(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 2) {
                Text(album.title).lineLimit(2)
                Text("\(album.count)").font(.subheadline).foregroundStyle(Theme.soft).monospacedDigit()
            }
            Spacer()
            if album.id == library.album?.id { Image(systemName: "checkmark").foregroundStyle(Theme.film) }
        }
        .frame(minHeight: 76)
        .contentShape(.rect)
    }
}

struct AssetThumb: View {
    let asset: PHAsset
    let images: PHCachingImageManager
    @State private var image: UIImage?
    @State private var request: PHImageRequestID?

    var body: some View {
        Theme.face.aspectRatio(3 / 4, contentMode: .fit)
            .overlay { if let image { Image(uiImage: image).resizable().scaledToFill().allowsHitTesting(false) } }
            .clipped()
            .contentShape(.rect)
            .onAppear {
                guard image == nil else { return }
                let o = PHImageRequestOptions()
                o.deliveryMode = .opportunistic
                o.isNetworkAccessAllowed = true
                request = images.requestImage(for: asset, targetSize: CGSize(width: 360, height: 480), contentMode: .aspectFill, options: o) { im, _ in
                    if let im { Task { @MainActor in image = im } }
                }
            }
            .onDisappear { if let request { images.cancelImageRequest(request) }; request = nil }
    }
}

/// 권한 없이 쓰는 iOS 기본 선택기. 고른 순서를 지킨다.
struct SystemPicker: UIViewControllerRepresentable {
    let limit: Int
    let done: ([NSItemProvider]) -> Void

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var c = PHPickerConfiguration()
        c.filter = .livePhotos
        c.selectionLimit = limit
        c.selection = .ordered
        c.preferredAssetRepresentationMode = .current
        let v = PHPickerViewController(configuration: c)
        v.delegate = context.coordinator
        return v
    }
    func updateUIViewController(_ v: PHPickerViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(done: done) }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let done: ([NSItemProvider]) -> Void
        init(done: @escaping ([NSItemProvider]) -> Void) { self.done = done }
        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) { done(results.map(\.itemProvider)) }
    }
}
