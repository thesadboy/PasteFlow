import AppKit
import ImageIO
import SwiftUI

public final class AsyncImageCache {
    public static let shared = AsyncImageCache()

    private let cache = NSCache<NSString, NSImage>()
    private let decodeQueue = DispatchQueue(label: "com.nick.pasteflow.imageDecode", qos: .userInitiated, attributes: .concurrent)

    private init() {
        cache.countLimit = 120
        cache.totalCostLimit = 80 * 1024 * 1024 // ~80 MB
    }

    public func cachedImage(for key: String) -> NSImage? {
        cache.object(forKey: key as NSString)
    }

    public func invalidate(fileName: String) {
        cache.removeObject(forKey: "\(fileName)#thumb" as NSString)
        cache.removeObject(forKey: "\(fileName)#full" as NSString)
    }

    public func loadThumbnail(from url: URL, key: String, maxPixelSize: CGFloat = 520, completion: @escaping (NSImage?) -> Void) {
        let cacheKey = "\(key)#thumb"
        if let hit = cache.object(forKey: cacheKey as NSString) {
            completion(hit)
            return
        }
        decodeQueue.async { [weak self] in
            let image = Self.downsampledImage(at: url, maxPixelSize: maxPixelSize)
            if let image {
                let cost = Int(image.size.width * image.size.height * 4)
                self?.cache.setObject(image, forKey: cacheKey as NSString, cost: max(cost, 1))
            }
            DispatchQueue.main.async {
                completion(image)
            }
        }
    }

    private static func downsampledImage(at url: URL, maxPixelSize: CGFloat) -> NSImage? {
        guard let data = CryptoVault.shared.readDecrypted(from: url) else {
            return nil
        }
        let sourceOpts = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOpts) else {
            return NSImage(data: data)
        }
        let thumbOpts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: Int(maxPixelSize)
        ]
        guard let cgThumb = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOpts as CFDictionary) else {
            return NSImage(data: data)
        }
        return NSImage(cgImage: cgThumb, size: NSSize(width: cgThumb.width, height: cgThumb.height))
    }
}

final class AsyncImageLoaderState: ObservableObject {
    @Published var image: NSImage?
    private var loadedKey: String?

    func load(url: URL, key: String, maxPixelSize: CGFloat = 520) {
        if loadedKey == key, image != nil { return }
        loadedKey = key
        if let cached = AsyncImageCache.shared.cachedImage(for: "\(key)#thumb") {
            self.image = cached
            return
        }
        AsyncImageCache.shared.loadThumbnail(from: url, key: key, maxPixelSize: maxPixelSize) { [weak self] img in
            guard let self, self.loadedKey == key else { return }
            self.image = img
        }
    }
}

struct AsyncCardImage: View {
    let url: URL
    let cacheKey: String
    var maxPixelSize: CGFloat = 520
    var contentMode: ContentMode = .fit

    @StateObject private var loader = AsyncImageLoaderState()

    var body: some View {
        Group {
            if let img = loader.image {
                if contentMode == .fill {
                    Image(nsImage: img)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(nsImage: img)
                        .resizable()
                        .scaledToFit()
                }
            } else {
                Color.primary.opacity(0.06)
            }
        }
        .onAppear {
            loader.load(url: url, key: cacheKey, maxPixelSize: maxPixelSize)
        }
        .onChange(of: cacheKey) { newKey in
            loader.load(url: url, key: newKey, maxPixelSize: maxPixelSize)
        }
    }
}
