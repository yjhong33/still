import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

/// 사진 인화와 화면 합성. 편집 화면, 이어보기, 저장이 모두 이 코드를 쓴다.
enum Renderer {
    static let canvas = CGSize(width: 1080, height: 1920)
    static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
    /// 톤 계산을 화면 밝기 기준으로 하려고 작업 공간을 선형이 아닌 sRGB로 둔다.
    static let context = CIContext(options: [.workingColorSpace: sRGB, .cacheIntermediates: false])

    /// 똑바로 세운 원본을 화면에 꽉 채운다.
    static func background(_ image: CIImage, framing: Framing, size: CGSize) -> CIImage {
        placed(image, framing: framing, size: size).cropped(to: CGRect(origin: .zero, size: size))
    }

    /// 화면 밖으로 잘릴 곳까지 남긴 원본. 가장자리는 이어 칠해 빈 틈이 비치지 않는다.
    private static func placed(_ image: CIImage, framing: Framing, size: CGSize) -> CIImage {
        let e = image.extent
        let r = coverRect(source: e.size, canvas: size, framing: framing)
        let k = r.width / e.width
        return image
            .transformed(by: CGAffineTransform(translationX: -e.minX, y: -e.minY))
            .transformed(by: CGAffineTransform(scaleX: k, y: k), highQualityDownsample: true)
            .transformed(by: CGAffineTransform(translationX: r.minX, y: size.height - r.maxY))
            .clampedToExtent()
    }

    /// 영상 버퍼는 눕혀 저장되므로 트랙의 회전값으로 세운다. 회전값은 위가 원점이라 위아래를 뒤집어 적용한다.
    static func upright(_ image: CIImage, _ t: CGAffineTransform) -> CIImage {
        let flip = CGAffineTransform(scaleX: 1, y: -1)
        return image.transformed(by: flip.concatenating(t).concatenating(flip))
    }

    // MARK: 인화

    private static let photos: NSCache<NSString, CGImage> = {
        let c = NSCache<NSString, CGImage>()
        c.countLimit = 12
        return c
    }()

    /// 멈춘 프레임에서 담을 곳만 한 번 흑백으로 인화한다.
    static func photo(_ shot: Shot, capture: CGImage) -> CGImage? {
        let g = shot.contentRect(source: CGSize(width: capture.width, height: capture.height)), f = shot.framing
        let key = "\(shot.clip) \(shot.end) \(f.x) \(f.y) \(f.zoom) \(g) \(shot.focus.w) \(shot.tone.rawValue) \(capture.width)" as NSString
        if let done = photos.object(forKey: key) { return done }

        // 확대한 만큼 원본에서 바로 크게 읽어, 한 번 줄인 그림을 다시 늘리지 않는다.
        let k = shot.focusRect.width / g.width, size = CGSize(width: canvas.width * k, height: canvas.height * k)
        let rect = CGRect(x: g.minX * size.width, y: (1 - g.maxY) * size.height,
                          width: g.width * size.width, height: g.height * size.height).integral
        let gray = CIFilter.colorMatrix()
        gray.inputImage = placed(CIImage(cgImage: capture), framing: shot.framing, size: size).cropped(to: rect)
        let luma = CIVector(x: 0.30, y: 0.59, z: 0.11, w: 0)
        gray.rVector = luma
        gray.gVector = luma
        gray.bVector = luma
        guard let base = gray.outputImage else { return nil }

        let map = CIFilter.colorMap()
        map.inputImage = base
        map.gradientImage = strip(ToneCurve(histogram: histogram(base)).table(shot.tone))
        guard let toned = map.outputImage else { return nil }

        // 필름 입자. 밝기를 거의 바꾸지 않을 만큼만 섞는다.
        let mix = CIFilter.dissolveTransition()
        mix.inputImage = toned
        mix.targetImage = grain.cropped(to: rect)
        mix.time = Float(shot.tone.style.grain * 2 / 255)

        guard let out = context.createCGImage((mix.outputImage ?? toned).cropped(to: rect), from: rect, format: .RGBA8, colorSpace: sRGB) else { return nil }
        photos.setObject(out, forKey: key)
        return out
    }

    /// 늘 같은 입자. 씨앗을 고정해 미리보기와 저장본의 무늬까지 같게 한다.
    private static let grain: CIImage = {
        let n = 512
        var px = [UInt8](repeating: 255, count: n * n * 4)
        var seed: UInt32 = 7
        for i in 0..<(n * n) {
            seed ^= seed << 13
            seed ^= seed >> 17
            seed ^= seed << 5
            let v = UInt8(truncatingIfNeeded: seed >> 12)
            px[i * 4] = v
            px[i * 4 + 1] = v
            px[i * 4 + 2] = v
        }
        let tile = CIFilter.affineTile()
        tile.inputImage = CIImage(bitmapData: Data(px), bytesPerRow: n * 4, size: CGSize(width: n, height: n), format: .RGBA8, colorSpace: sRGB)
        tile.transform = .identity
        return tile.outputImage!
    }()

    private static func strip(_ table: [UInt8]) -> CIImage {
        var px = [UInt8](repeating: 255, count: 256 * 4)
        for i in 0..<256 { for c in 0..<3 { px[i * 4 + c] = table[i * 3 + c] } }
        return CIImage(bitmapData: Data(px), bytesPerRow: 1024, size: CGSize(width: 256, height: 1), format: .RGBA8, colorSpace: sRGB)
    }

    static func histogram(_ image: CIImage) -> [Int] {
        let e = image.extent, k = 128 / max(e.width, e.height)
        let small = image.transformed(by: CGAffineTransform(translationX: -e.minX, y: -e.minY).concatenating(CGAffineTransform(scaleX: k, y: k)), highQualityDownsample: true)
        let w = max(Int(e.width * k), 1), h = max(Int(e.height * k), 1)
        var px = [UInt8](repeating: 0, count: w * h * 4)
        context.render(small, toBitmap: &px, rowBytes: w * 4, bounds: CGRect(x: 0, y: 0, width: w, height: h), format: .RGBA8, colorSpace: sRGB)
        var out = [Int](repeating: 0, count: 256)
        for i in stride(from: 0, to: px.count, by: 4) { out[Int(px[i])] += 1 }
        return out
    }

    // MARK: 얹기

    /// 테두리와 그림자까지 그린 투명한 화면 한 장. 이 그림을 그대로 얹기만 하므로 사진은 움직이지 않는다.
    static func overlay(_ shot: Shot, capture: CGImage, size: CGSize = canvas) -> CGImage? {
        guard let photo = photo(shot, capture: capture) else { return nil }
        let q = shot.focusRect, edge = shot.border.edges
        let r = CGRect(x: q.minX * size.width, y: q.minY * size.height, width: q.width * size.width, height: q.height * size.height)
        let w = r.width
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let c = ctx.cgContext
            let paper: UIColor = switch shot.border {
            case .thin, .none: UIColor(red: 0.047, green: 0.043, blue: 0.043, alpha: 1)
            case .contact: UIColor(red: 0.082, green: 0.094, blue: 0.102, alpha: 1)
            case .strip: UIColor(red: 0.902, green: 0.875, blue: 0.843, alpha: 1)
            }
            c.saveGState()
            c.setShadow(offset: CGSize(width: 0, height: size.width * 0.008), blur: size.width * 0.028, color: UIColor(white: 0, alpha: 0.42).cgColor)
            paper.setFill()
            // 테두리가 없을 때는 사진 밖으로 색이 비치지 않게 살짝 안쪽만 칠한다.
            let inset = shot.border == .none ? 1.0 : 0
            c.fill(CGRect(x: r.minX - edge.left * w, y: r.minY - edge.top * w,
                          width: w * (1 + edge.left + edge.right), height: r.height + (edge.top + edge.bottom) * w).insetBy(dx: inset, dy: inset))
            c.restoreGState()
            c.saveGState()
            UIBezierPath(roundedRect: r, cornerRadius: edge.radius * w).addClip()
            c.interpolationQuality = .high
            UIImage(cgImage: photo).draw(in: r)
            c.restoreGState()
            if shot.border == .strip {
                UIColor(red: 0.043, green: 0.035, blue: 0.035, alpha: 1).setFill()
                c.fill(CGRect(x: r.minX - 0.022 * w, y: r.minY, width: 0.022 * w, height: r.height))
                c.fill(CGRect(x: r.maxX, y: r.minY, width: 0.012 * w, height: r.height))
            }
        }.cgImage
    }

    /// 편집 화면의 정지 미리보기
    static func still(_ shot: Shot, capture: CGImage, withPrint: Bool, size: CGSize = CGSize(width: 720, height: 1280)) -> CGImage? {
        var image = background(CIImage(cgImage: capture), framing: shot.framing, size: size)
        if withPrint, let top = overlay(shot, capture: capture, size: size) { image = CIImage(cgImage: top).composited(over: image) }
        return context.createCGImage(image, from: CGRect(origin: .zero, size: size), format: .RGBA8, colorSpace: sRGB)
    }
}
