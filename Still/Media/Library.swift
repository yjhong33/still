import Observation
import Photos
import UIKit

/// 사진 보관함을 iPhone의 앨범 단위로 읽는다. 원본 데이터는 고른 뒤에만 읽는다.
@MainActor @Observable
final class Library: NSObject, PHPhotoLibraryChangeObserver {
    struct Album: Identifiable, @unchecked Sendable {
        let id: String, title: String
        let assets: PHFetchResult<PHAsset>
        var count: Int { assets.count }
        var cover: PHAsset? { assets.firstObject }
    }

    private(set) var status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    private(set) var albums: [Album] = []
    private(set) var album: Album?
    private(set) var isLoading = false
    var onlyLive = true { didSet { if onlyLive != oldValue { Task { await load() } } } }

    @ObservationIgnored let images = PHCachingImageManager()
    @ObservationIgnored private var watching = false
    @ObservationIgnored private var ticket = 0

    var canRead: Bool { status == .authorized || status == .limited }
    var count: Int { album?.count ?? 0 }
    func asset(at i: Int) -> PHAsset? { album.flatMap { i < $0.count ? $0.assets.object(at: i) : nil } }

    func start() async {
        if status == .notDetermined { status = await PHPhotoLibrary.requestAuthorization(for: .readWrite) }
        guard canRead else { return }
        if !watching { PHPhotoLibrary.shared().register(self); watching = true }
        await load()
    }

    func refreshStatus() async {
        let now = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard now != status else { return }
        status = now
        await start()
    }

    func open(_ a: Album) { album = a }

    /// 최근 항목을 먼저 보여 주고, 앨범 목록은 이어서 채운다. 보던 앨범은 그대로 둔다.
    private func load() async {
        guard canRead else { return }
        ticket += 1
        let mine = ticket, live = onlyLive
        isLoading = true
        if album == nil {
            let first = await Task.detached(priority: .userInitiated) { Library.recents(live) }.value
            guard mine == ticket else { return }
            album = first
        }
        let all = await Task.detached(priority: .userInitiated) { Library.read(live) }.value
        guard mine == ticket else { return }
        albums = all
        album = all.first { $0.id == album?.id } ?? all.first
        isLoading = false
    }

    private nonisolated static func make(_ c: PHAssetCollection, _ onlyLive: Bool) -> Album {
        let o = PHFetchOptions()
        o.predicate = onlyLive ? NSPredicate(format: "(mediaSubtypes & %d) != 0", PHAssetMediaSubtype.photoLive.rawValue) : nil
        o.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        return Album(id: c.localIdentifier, title: c.localizedTitle ?? tr("이름 없는 앨범"), assets: PHAsset.fetchAssets(in: c, options: o))
    }

    private nonisolated static func recents(_ onlyLive: Bool) -> Album? {
        PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: .smartAlbumUserLibrary, options: nil).firstObject.map { make($0, onlyLive) }
    }

    /// 최근 항목, 즐겨찾는 항목, 셀피, 그리고 직접 만든 앨범. 최근 항목 말고는 비어 있으면 뺀다.
    private nonisolated static func read(_ onlyLive: Bool) -> [Album] {
        var rest: [Album] = []
        for kind in [PHAssetCollectionSubtype.smartAlbumFavorites, .smartAlbumSelfPortraits] {
            PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: kind, options: nil).enumerateObjects { c, _, _ in rest.append(make(c, onlyLive)) }
        }
        PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil).enumerateObjects { c, _, _ in rest.append(make(c, onlyLive)) }
        return [recents(onlyLive)].compactMap { $0 } + rest.filter { $0.count > 0 }
    }

    nonisolated func photoLibraryDidChange(_ changeInstance: PHChange) {
        Task { @MainActor in await self.load() }
    }
}
