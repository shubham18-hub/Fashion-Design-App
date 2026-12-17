import UIKit
import ImageIO

/// Bundled and user images in two thread-safe NSCache tiers:
/// • full resolution – decoded ahead of display (`preparingForDisplay`), used by canvas items, detail
///   views and exports (which still load synchronously so PDF / snapshot rendering always has them);
/// • thumbnails – downsampled with ImageIO to ~400 px off the main thread, for grids, the slide strip
///   and the Library panel (`ThumbnailImage` loads them with `.task` and fades them in).
enum ImageStore {
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 300 * 1024 * 1024
        return cache
    }()
    private static let thumbnails: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 600
        return cache
    }()
    private static let aspects = NSCache<NSString, NSNumber>()

    static var directory: URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let url = base.appendingPathComponent("Images", isDirectory: true)
        if !FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
        return url
    }

    static func image(for ref: ImageRef?) -> UIImage? {
        guard let ref = ref, !ref.isEmpty else { return nil }
        if let cached = cache.object(forKey: ref as NSString) { return cached }
        var loaded: UIImage?
        if ref.hasPrefix("asset:") {
            loaded = UIImage(named: String(ref.dropFirst(6)))
        } else if ref.hasPrefix("file:") {
            let url = directory.appendingPathComponent(String(ref.dropFirst(5)))
            loaded = UIImage(contentsOfFile: url.path)
        }
        // Decode once now (not lazily at first draw), so scrolling and gestures never pay for it.
        if let raw = loaded {
            let decoded = raw.preparingForDisplay() ?? raw
            cache.setObject(decoded, forKey: ref as NSString, cost: decoded.memoryCost)
            loaded = decoded
        }
        return loaded
    }

    // MARK: Off-main loading

    /// Loads and decodes a full-resolution picture off the main thread (cached afterwards).
    static func loadImage(for ref: ImageRef?) async -> UIImage? {
        guard let ref = ref, !ref.isEmpty else { return nil }
        if let hit = cache.object(forKey: ref as NSString) { return hit }
        return await Task.detached(priority: .userInitiated) { ImageStore.image(for: ref) }.value
    }

    /// Full-resolution picture if it is already decoded in memory (never touches the disk).
    static func cachedImage(for ref: ImageRef?) -> UIImage? {
        guard let ref = ref, !ref.isEmpty else { return nil }
        return cache.object(forKey: ref as NSString)
    }

    /// Loads and decodes full-resolution pictures in the background (e.g. a page's photos when it opens),
    /// so the canvas finds them in the cache instead of reading the disk on the main thread.
    static func prefetch(_ refs: [ImageRef]) {
        let missing = refs.filter { !$0.isEmpty && cache.object(forKey: $0 as NSString) == nil }.uniqued()
        guard !missing.isEmpty else { return }
        Task.detached(priority: .utility) {
            for ref in missing { _ = ImageStore.image(for: ref) }
        }
    }

    private static func thumbnailKey(_ ref: ImageRef, _ maxPixel: CGFloat) -> NSString {
        "\(ref)@\(Int(maxPixel))" as NSString
    }

    /// Thumbnail if it is already in memory (safe to call from a view body).
    static func cachedThumbnail(for ref: ImageRef?, maxPixel: CGFloat = 400) -> UIImage? {
        guard let ref = ref, !ref.isEmpty else { return nil }
        return thumbnails.object(forKey: thumbnailKey(ref, maxPixel))
    }

    /// Downsampled thumbnail (longest side ≤ `maxPixel`), made off the main thread and cached.
    static func thumbnail(for ref: ImageRef?, maxPixel: CGFloat = 400) async -> UIImage? {
        guard let ref = ref, !ref.isEmpty else { return nil }
        let key = thumbnailKey(ref, maxPixel)
        if let hit = thumbnails.object(forKey: key) { return hit }
        return await Task.detached(priority: .userInitiated) { () -> UIImage? in
            guard let made = ImageStore.makeThumbnail(ref, maxPixel: maxPixel) else { return nil }
            ImageStore.thumbnails.setObject(made, forKey: key)
            return made
        }.value
    }

    private static func makeThumbnail(_ ref: ImageRef, maxPixel: CGFloat) -> UIImage? {
        // A picture already in memory (e.g. just edited and not yet on disk).
        if let full = cache.object(forKey: ref as NSString) {
            return downscaled(full, maxPixel: maxPixel)
        }
        if ref.hasPrefix("file:") {
            let url = directory.appendingPathComponent(String(ref.dropFirst(5)))
            let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
            guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions as CFDictionary) else { return nil }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixel
            ]
            guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
            return UIImage(cgImage: cg)
        }
        if ref.hasPrefix("asset:"), let full = UIImage(named: String(ref.dropFirst(6))) {
            return downscaled(full, maxPixel: maxPixel)
        }
        return nil
    }

    private static func downscaled(_ image: UIImage, maxPixel: CGFloat) -> UIImage {
        let pixelW = image.size.width * image.scale, pixelH = image.size.height * image.scale
        let longest = max(pixelW, pixelH)
        guard longest > maxPixel, longest > 0 else { return image.preparingForDisplay() ?? image }
        let factor = maxPixel / longest
        let size = CGSize(width: (pixelW * factor).rounded(), height: (pixelH * factor).rounded())
        return image.preparingThumbnail(of: size) ?? image
    }

    private static let writer = DispatchQueue(label: "ImageStore.writer", qos: .utility)

    /// Keeps an edited picture in memory straight away and writes it to disk in the background
    /// (PNG, so transparency from erasing is kept). Used by the eraser and picture editor so they stay smooth.
    static func saveQuickly(_ image: UIImage) -> ImageRef {
        let upright = image.isUprightScale1 ? image : image.normalized(maxDimension: 2400)
        let name = UUID().uuidString + ".png"
        let ref = "file:" + name
        cache.setObject(upright, forKey: ref as NSString)
        let url = directory.appendingPathComponent(name)
        writer.async {
            if let data = upright.pngData() { try? data.write(to: url, options: .atomic) }
        }
        return ref
    }

    /// Saves a user image to disk and returns its reference.
    static func save(_ image: UIImage, preferPNG: Bool = false) -> ImageRef? {
        let normalized = image.normalized(maxDimension: 2400)
        let name = UUID().uuidString + (preferPNG ? ".png" : ".jpg")
        let data = preferPNG ? normalized.pngData() : normalized.jpegData(compressionQuality: 0.9)
        guard let bytes = data else { return nil }
        do {
            try bytes.write(to: directory.appendingPathComponent(name), options: .atomic)
        } catch {
            return nil
        }
        let ref = "file:" + name
        cache.setObject(normalized, forKey: ref as NSString)
        return ref
    }

    /// JPEG save for snapshots (project covers): cached in memory at once, encoded and written to
    /// disk on the background writer, so the main thread never waits for it.
    static func saveJPEGInBackground(_ image: UIImage) -> ImageRef {
        let name = UUID().uuidString + ".jpg"
        let ref = "file:" + name
        cache.setObject(image, forKey: ref as NSString, cost: image.memoryCost)
        let url = directory.appendingPathComponent(name)
        writer.async {
            if let data = image.jpegData(compressionQuality: 0.85) { try? data.write(to: url, options: .atomic) }
        }
        return ref
    }

    /// Width ÷ height. Read from the file header (no full decode) and cached, so masonry grids can lay
    /// out without loading every picture on the main thread.
    static func aspectRatio(for ref: ImageRef?) -> CGFloat {
        guard let ref = ref, !ref.isEmpty else { return 1 }
        if let known = aspects.object(forKey: ref as NSString) { return CGFloat(known.doubleValue) }
        var ratio: CGFloat = 1
        if let img = cache.object(forKey: ref as NSString), img.size.height > 0 {
            ratio = img.size.width / img.size.height
        } else if ref.hasPrefix("file:") {
            let url = directory.appendingPathComponent(String(ref.dropFirst(5)))
            if let source = CGImageSourceCreateWithURL(url as CFURL, nil),
               let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
               let w = props[kCGImagePropertyPixelWidth] as? CGFloat, let h = props[kCGImagePropertyPixelHeight] as? CGFloat, h > 0 {
                let orientation = props[kCGImagePropertyOrientation] as? UInt32 ?? 1
                ratio = (5...8).contains(orientation) ? h / w : w / h
            }
        } else if let img = image(for: ref), img.size.height > 0 {
            ratio = img.size.width / img.size.height
        }
        aspects.setObject(NSNumber(value: Double(ratio)), forKey: ref as NSString)
        return ratio
    }

    static func deleteFile(_ ref: ImageRef?) {
        guard let ref = ref, ref.hasPrefix("file:") else { return }
        cache.removeObject(forKey: ref as NSString)
        aspects.removeObject(forKey: ref as NSString)
        // On the writer queue, after any background write of the same file.
        let url = directory.appendingPathComponent(String(ref.dropFirst(5)))
        writer.async { try? FileManager.default.removeItem(at: url) }
    }

    static func removeAllUserImages() {
        cache.removeAllObjects()
        thumbnails.removeAllObjects()
        aspects.removeAllObjects()
        try? FileManager.default.removeItem(at: directory)
    }
}

extension UIImage {
    /// Approximate decoded size in bytes (NSCache cost).
    var memoryCost: Int {
        let pixels = size.width * scale * size.height * scale
        return Int(pixels * 4)
    }

    /// True when the image is already upright at scale 1 (no redraw needed).
    var isUprightScale1: Bool { imageOrientation == .up && scale == 1 && cgImage != nil }

    /// Redraws the image upright at scale 1, limited to `maxDimension` pixels.
    func normalized(maxDimension: CGFloat) -> UIImage {
        let longest = max(size.width, size.height)
        guard longest > 0 else { return self }
        let factor = min(1, maxDimension / longest)
        let target = CGSize(width: (size.width * factor).rounded(), height: (size.height * factor).rounded())
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }

    /// Crops using a rectangle expressed in 0...1 coordinates of the image.
    func cropped(toNormalized rect: CGRect) -> UIImage? {
        let upright = imageOrientation == .up && scale == 1 ? self : normalized(maxDimension: 4096)
        guard let cg = upright.cgImage else { return nil }
        let w = CGFloat(cg.width), h = CGFloat(cg.height)
        let clamped = rect.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        guard !clamped.isNull, clamped.width > 0, clamped.height > 0 else { return nil }
        let pixels = CGRect(x: clamped.minX * w, y: clamped.minY * h, width: clamped.width * w, height: clamped.height * h).integral
        guard let result = cg.cropping(to: pixels) else { return nil }
        return UIImage(cgImage: result)
    }

    func rotatedClockwise() -> UIImage {
        let upright = normalized(maxDimension: 4096)
        let newSize = CGSize(width: upright.size.height, height: upright.size.width)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: newSize, format: format).image { ctx in
            ctx.cgContext.translateBy(x: newSize.width / 2, y: newSize.height / 2)
            ctx.cgContext.rotate(by: .pi / 2)
            upright.draw(in: CGRect(x: -upright.size.width / 2, y: -upright.size.height / 2, width: upright.size.width, height: upright.size.height))
        }
    }
}
