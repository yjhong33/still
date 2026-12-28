import Foundation
import Photos
import PhotosUI
import UniformTypeIdentifiers

/// Live Photo에서 영상만 꺼내 앱 안으로 복사한다. 원본은 읽기만 한다.
enum Importer {
    enum Problem: Error { case noMotion, network, failed }

    static func motion(of resources: [PHAssetResource]) -> PHAssetResource? {
        // 사진 앱에서 편집했다면 편집된 영상을 먼저 쓴다.
        resources.first { $0.type == .fullSizePairedVideo } ?? resources.first { $0.type == .pairedVideo }
    }

    static func copy(_ asset: PHAsset, to url: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        guard let r = motion(of: PHAssetResource.assetResources(for: asset)) else { throw Problem.noMotion }
        try await copy(r, to: url, progress: progress)
    }

    static func copy(_ resource: PHAssetResource, to url: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        try? FileManager.default.removeItem(at: url)
        guard FileManager.default.createFile(atPath: url.path, contents: nil) else { throw Problem.failed }
        let file = try FileHandle(forWritingTo: url)
        defer { try? file.close() }
        let options = PHAssetResourceRequestOptions()
        options.isNetworkAccessAllowed = true
        options.progressHandler = progress // iCloud에서 받을 때만 불린다
        let box = RequestBox()
        do {
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
                    let id = PHAssetResourceManager.default().requestData(for: resource, options: options) { data in
                        do { try file.write(contentsOf: data) } catch { box.fail(error) }
                    } completionHandler: { error in
                        if let e = box.error ?? error { c.resume(throwing: e) } else { c.resume() }
                    }
                    box.set(id)
                }
            } onCancel: { box.cancel() }
            try Task.checkCancellation()
        } catch {
            try? FileManager.default.removeItem(at: url)
            try Task.checkCancellation()
            let e = error as NSError
            if e.domain == PHPhotosErrorDomain, [PHPhotosError.networkError.rawValue, PHPhotosError.networkAccessRequired.rawValue].contains(e.code) { throw Problem.network }
            throw error
        }
    }

    /// 사진 접근을 허용하지 않았을 때 쓰는 iOS 기본 선택기의 결과
    static func copy(_ item: NSItemProvider, to url: URL) async throws {
        let bundle = "com.apple.live-photo-bundle"
        if item.hasItemConformingToTypeIdentifier(bundle), (try? await copyBundle(item, bundle, to: url)) != nil { return }
        guard item.canLoadObject(ofClass: PHLivePhoto.self) else { throw Problem.noMotion }
        let live = try await withCheckedThrowingContinuation { (c: CheckedContinuation<PHLivePhoto, Error>) in
            item.loadObject(ofClass: PHLivePhoto.self) { object, error in
                if let live = object as? PHLivePhoto { c.resume(returning: live) } else { c.resume(throwing: error ?? Problem.failed) }
            }
        }
        guard let r = motion(of: PHAssetResource.assetResources(for: live)) else { throw Problem.noMotion }
        try await copy(r, to: url) { _ in }
    }

    private static func copyBundle(_ item: NSItemProvider, _ type: String, to url: URL) async throws {
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            item.loadFileRepresentation(forTypeIdentifier: type) { folder, error in
                // 이 블록이 끝나면 임시 폴더가 사라지므로 여기서 복사한다.
                do {
                    guard let folder else { throw error ?? Problem.failed }
                    let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
                    guard let movie = files.first(where: { UTType(filenameExtension: $0.pathExtension)?.conforms(to: .movie) == true }) else { throw Problem.noMotion }
                    try? FileManager.default.removeItem(at: url)
                    try FileManager.default.copyItem(at: movie, to: url)
                    c.resume()
                } catch { c.resume(throwing: error) }
            }
        }
    }
}

private final class RequestBox: @unchecked Sendable {
    private let lock = NSLock()
    private var id: PHAssetResourceDataRequestID?
    private var cancelled = false
    private var failure: Error?

    var error: Error? { lock.withLock { failure } }
    func fail(_ e: Error) { lock.withLock { failure = failure ?? e } }
    func set(_ new: PHAssetResourceDataRequestID) {
        let now = lock.withLock { id = new; return cancelled }
        if now { PHAssetResourceManager.default().cancelDataRequest(new) }
    }
    func cancel() {
        let old = lock.withLock { cancelled = true; return id }
        if let old { PHAssetResourceManager.default().cancelDataRequest(old) }
    }
}
