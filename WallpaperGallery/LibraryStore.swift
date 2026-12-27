import Foundation

/// 壁纸库：内置清单（Resources/Wallpapers/manifest.json）+ 电脑同步（Documents/Synced）+ 相册导入（Documents/Imported）
final class LibraryStore: ObservableObject {
    @Published var items: [WallpaperItem] = []
    /// "all" / "builtin" / "synced" / "imported"
    @Published var filter: String = "all"
    @Published var query: String = ""

    static var documentsDir: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    static var importedDir: URL {
        documentsDir.appendingPathComponent("Imported", isDirectory: true)
    }

    static var syncedDir: URL {
        documentsDir.appendingPathComponent("Synced", isDirectory: true)
    }

    init() {
        load()
    }

    var builtinCount: Int { items.filter { $0.isBuiltin }.count }
    var syncedCount: Int { items.filter { $0.isSynced }.count }
    var importedCount: Int { items.filter { $0.isLocal }.count }

    var filteredItems: [WallpaperItem] {
        var list = items
        switch filter {
        case "builtin": list = list.filter { $0.isBuiltin }
        case "synced": list = list.filter { $0.isSynced }
        case "imported": list = list.filter { $0.isLocal }
        default: break
        }
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !q.isEmpty {
            list = list.filter { item in
                let hay = (item.title + " " + (item.tags ?? []).joined(separator: " ")).lowercased()
                return hay.contains(q)
            }
        }
        return list
    }

    /// 重新扫描：内置清单 + 电脑同步 + 相册导入的图片
    func load() {
        var result: [WallpaperItem] = []
        let fm = FileManager.default

        // 1) 内置壁纸
        if let manifestURL = ResourceLocator.manifestURL,
           let data = try? Data(contentsOf: manifestURL),
           let decoded = try? JSONDecoder().decode([WallpaperItem].self, from: data) {
            result.append(contentsOf: decoded.filter { $0.kind == "image" })
        }
        let builtinIds = Set(result.map { $0.id })

        try? fm.createDirectory(at: Self.importedDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: Self.syncedDir, withIntermediateDirectories: true)

        // 2) 电脑同步的壁纸
        var synced: [WallpaperItem] = []
        let syncedManifest = Self.syncedDir.appendingPathComponent("manifest.json")
        if let data = try? Data(contentsOf: syncedManifest),
           let decoded = try? JSONDecoder().decode([WallpaperItem].self, from: data) {
            for it in decoded where !builtinIds.contains(it.id) {
                let name = (it.path as NSString).lastPathComponent
                let file = Self.syncedDir.appendingPathComponent(name)
                if fm.fileExists(atPath: file.path) {
                    synced.append(WallpaperItem(
                        id: it.id,
                        title: it.title,
                        kind: "image",
                        path: "Synced/" + name,
                        tags: it.tags,
                        desc: it.desc,
                        workshopID: it.workshopID,
                        width: it.width,
                        height: it.height
                    ))
                }
            }
        }

        // 3) 相册导入的图片
        var localItems: [WallpaperItem] = []
        if let files = try? fm.contentsOfDirectory(
            at: Self.importedDir,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) {
            let allowed: Set<String> = ["jpg", "jpeg", "png", "heic", "heif", "gif", "webp", "bmp"]
            let images = files.filter { allowed.contains($0.pathExtension.lowercased()) }
            let sorted = images.sorted { a, b in
                let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date.distantPast
                let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date.distantPast
                return da > db
            }
            for (index, file) in sorted.enumerated() {
                localItems.append(WallpaperItem(
                    id: "local-" + file.lastPathComponent,
                    title: "我的图片 \(sorted.count - index)",
                    kind: "image",
                    path: "Imported/" + file.lastPathComponent,
                    tags: ["我的图片"],
                    desc: "从相册导入的静态图片",
                    workshopID: nil,
                    width: nil,
                    height: nil
                ))
            }
        }

        self.items = localItems + synced + result
    }
}