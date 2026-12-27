import Foundation
import UIKit
import ImageIO

/// 负责在 App 的 Bundle 与 Documents 里定位壁纸文件，并缓存缩略图 / 大图
enum ResourceLocator {
    private static let thumbCache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 400
        return c
    }()
    private static let imageCache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 5
        return c
    }()

    /// App 包里 Wallpapers 文件夹的位置（内含 manifest.json / images / thumbs）
    static var wallpapersRoot: URL? {
        if let url = Bundle.main.url(forResource: "Wallpapers", withExtension: nil) {
            return url
        }
        if let base = Bundle.main.resourceURL {
            let url = base.appendingPathComponent("Wallpapers", isDirectory: true)
            if FileManager.default.fileExists(atPath: url.path) {
                return url
            }
        }
        return nil
    }

    static var manifestURL: URL? {
        guard let root = wallpapersRoot else { return nil }
        let url = root.appendingPathComponent("manifest.json")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// 定位一张壁纸对应的文件
    static func url(forPath path: String) -> URL? {
        if path.hasPrefix("Imported/") || path.hasPrefix("Synced/") {
            let url = LibraryStore.documentsDir.appendingPathComponent(path)
            return FileManager.default.fileExists(atPath: url.path) ? url : nil
        }
        guard let root = wallpapersRoot else { return nil }
        let url = root.appendingPathComponent(path)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    static func url(for item: WallpaperItem) -> URL? {
        url(forPath: item.path)
    }

    /// 转换壁纸时一并生成的网格缩略图（560px 宽）
    /// - 内置壁纸：Wallpapers/thumbs/<文件名>.jpg（App 包内）
    /// - 电脑同步壁纸：Documents/Synced/thumbs/<文件名>.jpg（v6.5 起由电脑端随图推送，列表加载更快）
    static func bundledThumbURL(for item: WallpaperItem) -> URL? {
        let name = (item.path as NSString).lastPathComponent
        if item.isBuiltin {
            guard let root = wallpapersRoot else { return nil }
            let url = root.appendingPathComponent("thumbs").appendingPathComponent(name)
            return FileManager.default.fileExists(atPath: url.path) ? url : nil
        }
        if item.isSynced {
            let url = LibraryStore.syncedDir.appendingPathComponent("thumbs").appendingPathComponent(name)
            return FileManager.default.fileExists(atPath: url.path) ? url : nil
        }
        return nil
    }

    /// 同步取缓存里的缩略图（不触发解码）。卡片创建时先问一下：命中就直接显示，避免「占位图 → 换图」的闪动和额外布局。
    static func cachedThumbnail(for item: WallpaperItem, maxPixel: CGFloat = 520) -> UIImage? {
        if let tURL = bundledThumbURL(for: item) {
            return thumbCache.object(forKey: tURL.path as NSString)
        }
        guard let url = url(for: item) else { return nil }
        return thumbCache.object(forKey: (url.path + "#t\(Int(maxPixel))") as NSString)
    }

    /// 在后台线程取卡片缩略图（缓存命中直接返回；没有预生成缩略图时再从原图降采样）。不会阻塞主线程。
    static func thumbnailAsync(for item: WallpaperItem, maxPixel: CGFloat = 520) async -> UIImage? {
        if let tURL = bundledThumbURL(for: item) {
            let key = tURL.path as NSString
            if let cached = thumbCache.object(forKey: key) { return cached }
            let image: UIImage? = await Task.detached(priority: .userInitiated) { () -> UIImage? in
                guard let data = try? Data(contentsOf: tURL), let ui = UIImage(data: data) else { return nil }
                _ = ui.cgImage?.dataProvider?.data   // 在后台线程把像素真正解码出来
                return ui
            }.value
            if let image = image { thumbCache.setObject(image, forKey: key) }
            return image
        }
        guard let url = url(for: item) else { return nil }
        let key = (url.path + "#t\(Int(maxPixel))") as NSString
        if let cached = thumbCache.object(forKey: key) { return cached }
        let image: UIImage? = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            let opts: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixel,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true
            ]
            guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
            return UIImage(cgImage: cg)
        }.value
        if let image = image { thumbCache.setObject(image, forKey: key) }
        return image
    }

    /// 完整图片（后台线程解码，全屏浏览用；已缓存时立即返回）
    static func fullImageAsync(for item: WallpaperItem) async -> UIImage? {
        guard let url = url(for: item) else { return nil }
        let key = url.path as NSString
        if let cached = imageCache.object(forKey: key) { return cached }
        let image: UIImage? = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            guard let data = try? Data(contentsOf: url), let ui = UIImage(data: data) else { return nil }
            _ = ui.cgImage?.dataProvider?.data
            return ui
        }.value
        if let image = image { imageCache.setObject(image, forKey: key) }
        return image
    }

    /// 完整图片（同步版，保存到相册等场景用）
    static func uiImage(for item: WallpaperItem) -> UIImage? {
        guard let url = url(for: item) else { return nil }
        let key = url.path as NSString
        if let cached = imageCache.object(forKey: key) {
            return cached
        }
        guard let image = UIImage(contentsOfFile: url.path) else { return nil }
        imageCache.setObject(image, forKey: key)
        return image
    }
}