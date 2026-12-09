import AppKit
import SwiftUI

/// Small in-memory image cache with downsampling, so paging through results is instant and light on RAM.
@MainActor
final class ImageLoader {
    static let shared = ImageLoader()

    private let cache = NSCache<NSURL, NSImage>()
    private var inFlight: [URL: Task<NSImage?, Never>] = [:]
    private let session: URLSession

    private init() {
        cache.countLimit = 80
        cache.totalCostLimit = 40 * 1024 * 1024
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 12
        cfg.requestCachePolicy = .returnCacheDataElseLoad
        cfg.urlCache = URLCache(memoryCapacity: 8 * 1024 * 1024, diskCapacity: 60 * 1024 * 1024)
        session = URLSession(configuration: cfg)
    }

    func cached(_ url: URL) -> NSImage? { cache.object(forKey: url as NSURL) }

    func load(_ url: URL) async -> NSImage? {
        if let img = cached(url) { return img }
        if let t = inFlight[url] { return await t.value }
        let task = Task<NSImage?, Never> { [session] in
            for attempt in 0..<2 {
                do {
                    var req = URLRequest(url: url)
                    req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.2 Safari/605.1.15", forHTTPHeaderField: "User-Agent")
                    let (data, resp) = try await session.data(for: req)
                    guard (resp as? HTTPURLResponse)?.statusCode ?? 200 < 400 else { continue }
                    if let img = Self.downsample(data, maxPixel: 640) { return img }
                } catch {
                    if attempt == 0 { try? await Task.sleep(for: .milliseconds(400)) }
                }
            }
            return nil
        }
        inFlight[url] = task
        let img = await task.value
        inFlight[url] = nil
        if let img { cache.setObject(img, forKey: url as NSURL, cost: Int(img.size.width * img.size.height * 4)) }
        return img
    }

    func prefetch(_ urls: [URL]) {
        for u in urls where cached(u) == nil { Task { _ = await load(u) } }
    }

    nonisolated static func downsample(_ data: Data, maxPixel: Int) -> NSImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }
}

/// Product image with placeholder and graceful failure (the product stays visible either way).
struct RemoteImage: View {
    let url: URL?
    var contentMode: ContentMode = .fit

    @State private var image: NSImage?
    @State private var failed = false

    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
                    .transition(.opacity)
            } else if failed || url == nil {
                Image(systemName: "photo")
                    .font(.system(size: 28))
                    .foregroundStyle(.tertiary)
            } else {
                ProgressView().controlSize(.small)
            }
        }
        .task(id: url) {
            image = url.flatMap { ImageLoader.shared.cached($0) }
            failed = false
            guard image == nil, let url else { return }
            let img = await ImageLoader.shared.load(url)
            withAnimation(.easeOut(duration: 0.15)) {
                image = img
                failed = img == nil
            }
        }
    }
}
