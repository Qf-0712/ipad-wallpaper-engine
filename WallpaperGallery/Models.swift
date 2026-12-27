import Foundation

/// 一张静态壁纸。
/// - 内置壁纸：path = "images/w123.jpg"（打包在 App 里的 2360×1640 iPad 适配图片）
/// - 相册导入：path = "Imported/xxx.jpg"（Documents 目录）
/// - 电脑同步：path = "Synced/xxx.jpg"（Documents/Synced 目录，来自电脑助手）
struct WallpaperItem: Identifiable, Codable, Hashable {
    let id: String
    let title: String
    /// 目前只有 "image"
    let kind: String
    let path: String
    var tags: [String]?
    var desc: String?
    var workshopID: String?
    var width: Int?
    var height: Int?

    /// 相册导入的图片
    var isLocal: Bool { path.hasPrefix("Imported/") }
    /// 从电脑同步过来的图片
    var isSynced: Bool { path.hasPrefix("Synced/") }
    /// App 内置图片
    var isBuiltin: Bool { !isLocal && !isSynced }

    var badgeText: String {
        if isLocal { return "我的图片" }
        if isSynced { return "电脑同步" }
        return "iPad 适配"
    }

    var sizeText: String {
        if let w = width, let h = height, w > 0, h > 0 {
            return "\(w)×\(h)"
        }
        return ""
    }

    var metaText: String {
        var parts: [String] = [badgeText]
        let s = sizeText
        if !s.isEmpty { parts.append(s) }
        if let t = tags, let first = t.first, !first.isEmpty {
            parts.append(first)
        }
        return parts.joined(separator: " · ")
    }
}