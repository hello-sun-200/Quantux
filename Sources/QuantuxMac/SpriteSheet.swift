import AppKit
import CoreGraphics
import Foundation
import ImageIO

@MainActor
final class SpriteSheet {
    struct Frame {
        let image: CGImage
        let alpha: [UInt8]
        let width: Int
        let height: Int

        func isOpaque(at point: CGPoint, viewSize: CGSize, threshold: Double) -> Bool {
            guard viewSize.width > 0, viewSize.height > 0 else { return false }
            let x = max(0, min(width - 1, Int(point.x / viewSize.width * Double(width))))
            let y = max(0, min(height - 1, Int(point.y / viewSize.height * Double(height))))
            return Double(alpha[y * width + x]) / 255 >= threshold
        }
    }

    let manifest: AnimationManifest
    private let bundle: Bundle
    private var sources: [String: CGImage] = [:]
    private var cache: [String: Frame] = [:]

    init(bundle: Bundle = .main) throws {
        guard let imageURL = bundle.url(forResource: "quantux", withExtension: "png"),
              let imageSource = CGImageSourceCreateWithURL(imageURL as CFURL, nil),
              let source = CGImageSourceCreateImageAtIndex(imageSource, 0, nil) else {
            throw CocoaError(.fileReadNoSuchFile)
        }
        guard let manifestURL = bundle.url(forResource: "AnimationManifest", withExtension: "json") else {
            throw CocoaError(.fileReadNoSuchFile)
        }
        self.bundle = bundle
        self.sources["quantux"] = source
        self.manifest = try JSONDecoder().decode(AnimationManifest.self, from: Data(contentsOf: manifestURL))
    }

    func clip(named name: String) -> AnimationClip {
        manifest.clip(named: name) ?? manifest.clips[0]
    }

    func frame(sheet: String, row: Int, column: Int) -> Frame? {
        let key = "\(sheet)-\(row)-\(column)"
        if let cached = cache[key] { return cached }
        guard let source = source(named: sheet) else { return nil }
        let columns = source.width / manifest.cellWidth
        let rows = source.height / manifest.cellHeight
        guard row >= 0, row < rows, column >= 0, column < columns else { return nil }
        let rect = CGRect(
            x: column * manifest.cellWidth,
            y: row * manifest.cellHeight,
            width: manifest.cellWidth,
            height: manifest.cellHeight
        )
        guard let image = source.cropping(to: rect) else { return nil }
        let frame = Frame(
            image: image,
            alpha: alphaBytes(for: image),
            width: manifest.cellWidth,
            height: manifest.cellHeight
        )
        cache[key] = frame
        return frame
    }

    private func source(named name: String) -> CGImage? {
        if let source = sources[name] { return source }
        guard let url = bundle.url(forResource: name, withExtension: "png"),
              let imageSource = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(imageSource, 0, nil) else { return nil }
        sources[name] = image
        return image
    }

    private func alphaBytes(for image: CGImage) -> [UInt8] {
        let width = image.width
        let height = image.height
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(
            data: &rgba,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        ) else { return [UInt8](repeating: 255, count: width * height) }
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return stride(from: 3, to: rgba.count, by: 4).map { rgba[$0] }
    }
}
