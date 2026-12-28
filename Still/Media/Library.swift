import Observation
import Photos
import UIKit

/// 사진 보관함을 달 단위로 읽는다. 원본 데이터는 고른 뒤에만 읽는다.
@MainActor @Observable
final class Library: NSObject, PHPhotoLibraryChangeObserver {
    struct Day: Identifiable { let id: Date; let assets: [PHAsset] }

    private(set) var status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    private(set) var month: Date?
    private(set) var days: [Day] = []
    private(set) var older: Date?
    private(set) var newer: Date?
    private(set) var isLoading = false
    var onlyLive = true { didSet { if onlyLive != oldValue { Task { await load(month) } } } }

    @ObservationIgnored let images = PHCachingImageManager()
    @ObservationIgnored private var watching = false
    @ObservationIgnored private var ticket = 0

    var canRead: Bool { status == .authorized || status == .limited }

    func start() async {
        if status == .notDetermined { status = await PHPhotoLibrary.requestAuthorization(for: .readWrite) }
        guard canRead else { return }
        if !watching { PHPhotoLibrary.shared().register(self); watching = true }
        await load(month)
    }

    func refreshStatus() async {
        let now = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard now != status else { return }
        status = now
        await start()
    }

    func goOlder() async { await load(older) }
    func goNewer() async { await load(newer) }

    /// target이 든 달을 읽는다. nil이면 가장 최근 달.
    private func load(_ target: Date?) async {
        guard canRead else { return }
        ticket += 1
        let mine = ticket, live = onlyLive
        isLoading = true
        let r = await Task.detached(priority: .userInitiated) { Library.read(target, onlyLive: live) }.value
        guard mine == ticket else { return }
        (month, days, older, newer) = (r.month, r.days, r.older, r.newer)
        isLoading = false
    }

    private struct Page: @unchecked Sendable { var month: Date?; var days: [Day] = []; var older: Date?; var newer: Date? }

    private nonisolated static func fetch(_ onlyLive: Bool, _ format: String? = nil, _ args: [Any] = [], ascending: Bool = false, limit: Int = 0) -> PHFetchResult<PHAsset> {
        let o = PHFetchOptions()
        var parts: [NSPredicate] = []
        if onlyLive { parts.append(NSPredicate(format: "(mediaSubtypes & %d) != 0", PHAssetMediaSubtype.photoLive.rawValue)) }
        if let format { parts.append(NSPredicate(format: format, argumentArray: args)) }
        if !parts.isEmpty { o.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: parts) }
        o.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: ascending)]
        o.fetchLimit = limit
        return PHAsset.fetchAssets(with: o)
    }

    private nonisolated static func read(_ target: Date?, onlyLive: Bool) -> Page {
        var page = Page()
        guard let anchor = target ?? fetch(onlyLive, limit: 1).firstObject?.creationDate,
              let span = Calendar.current.dateInterval(of: .month, for: anchor) else { return page }
        page.month = span.start
        page.older = fetch(onlyLive, "creationDate < %@", [span.start as NSDate], limit: 1).firstObject?.creationDate
        page.newer = fetch(onlyLive, "creationDate >= %@", [span.end as NSDate], ascending: true, limit: 1).firstObject?.creationDate
        var groups: [Date: [PHAsset]] = [:]
        fetch(onlyLive, "creationDate >= %@ AND creationDate < %@", [span.start as NSDate, span.end as NSDate]).enumerateObjects { a, _, _ in
            guard let d = a.creationDate else { return }
            groups[Calendar.current.startOfDay(for: d), default: []].append(a)
        }
        page.days = groups.keys.sorted(by: >).map { Day(id: $0, assets: groups[$0]!) }
        return page
    }

    nonisolated func photoLibraryDidChange(_ changeInstance: PHChange) {
        Task { @MainActor in await self.load(self.month) }
    }
}
