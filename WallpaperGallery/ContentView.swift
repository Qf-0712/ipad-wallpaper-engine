import SwiftUI
import UIKit
import PhotosUI
import UniformTypeIdentifiers

struct ContentView: View {
    @StateObject private var store = LibraryStore()
    @State private var selected: WallpaperItem?
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var importing = false
    @State private var showPC = false
    /// 当前版本号（显示在页脚，方便截图时确认装的是哪一版）
    private let appVersion = "6.5"

    private struct FilterOption: Identifiable {
        let id: String
        let label: String
        let icon: String
    }

    private let gridSpacing: CGFloat = 16
    private let filters: [FilterOption] = [
        FilterOption(id: "all", label: "全部", icon: "square.grid.2x2.fill"),
        FilterOption(id: "builtin", label: "iPad 适配", icon: "ipad"),
        FilterOption(id: "synced", label: "电脑同步", icon: "desktopcomputer"),
        FilterOption(id: "imported", label: "我的图片", icon: "photo.fill")
    ]

    // MARK: - 响应式断点：按「可用宽度」决定列数（不写死设备方向）
    //   iPad 10 竖屏 820pt → 3 列（每张约 247pt）；横屏 1180pt → 4 列（每张约 271pt）；
    //   分屏 / 小窗更窄时自动降到 2 列、1 列；特宽（外接屏）最多 5 列。
    private func columnCount(for width: CGFloat) -> Int {
        switch width {
        case ..<430: return 1
        case ..<760: return 2
        case ..<1040: return 3
        case ..<1400: return 4
        default: return 5
        }
    }

    private func gridColumns(_ n: Int) -> [GridItem] {
        Array(repeating: GridItem(.flexible(minimum: 0, maximum: .infinity), spacing: gridSpacing, alignment: .top), count: n)
    }

    var body: some View {
        // v6.4：不再用 @State 中转宽度，直接用 GeometryReader 拿「系统这一帧真正分给我们的宽度」。
        // 竖屏 / 横屏翻转、分屏、iPadOS 26+ 窗口拖动缩放时，SwiftUI 会在同一帧按新宽度重建界面，
        // 不存在状态更新慢一拍、翻转后还按旧列数排版的问题。
        GeometryReader { proxy in
            mainContent(width: max(proxy.size.width, 1))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .tint(GlassTheme.blue)
        .preferredColorScheme(.light)
        .fullScreenCover(item: $selected) { item in
            Viewer(store: store, startItem: item)
        }
        .sheet(isPresented: $showPC) {
            PCConnectView(store: store)
        }
        .onChange(of: pickerItems) { _, newItems in
            if !newItems.isEmpty {
                importPhotos(newItems)
            }
        }
        // v6.5：从后台切回 App（比如刚用数据线同步完壁纸库）时自动重扫 Documents/Synced，不用手动杀进程
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            store.load()
        }
    }

    // MARK: - 按可用宽度排版的整页内容

    @ViewBuilder
    private func mainContent(width: CGFloat) -> some View {
        // 每次刷新只过滤一次，避免在 body 里重复计算
        let items = store.filteredItems
        let colCount = columnCount(for: width)
        let compact = width < 700
        let hPad: CGFloat = compact ? 16 : 24

        ZStack {
            LiquidBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header(compact: compact)
                    actionBar(compact: compact)
                    chipBar

                    if items.isEmpty {
                        emptyView
                    } else {
                        LazyVGrid(columns: gridColumns(colCount), spacing: gridSpacing) {
                            ForEach(items) { item in
                                Button {
                                    selected = item
                                } label: {
                                    WallpaperCard(item: item)
                                }
                                .buttonStyle(WallpaperCardButtonStyle())
                            }
                        }
                        // 列数变化（横竖屏翻转 / 窗口缩放）时整块按新列数重建：
                        // 直接用最终排版出现，不走旧格子被拉长压扁的变形动画，翻转干净利落。
                        .id("grid-\(colCount)")
                    }

                    Text("壁纸引擎 v\(appVersion) · 共 \(store.items.count) 张静态壁纸 · 按电脑端 Wallpaper Engine 的「订阅日期」由新到旧排列（最新订阅在前） · 竖屏自动排 3 列、横屏 4 列，窗口缩放时自动调整列数 · 不显示壁纸自带的时间文字 · 按 iPad 10 比例（2360×1640）完整渲染、不裁剪 · 点开全屏预览，右上角「保存到相册」后到系统「设置 → 墙纸」里换上")
                        .font(.footnote)
                        .foregroundStyle(GlassTheme.textSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)
                        .padding(.bottom, 24)
                }
                .padding(.horizontal, hPad)
                .padding(.top, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.immediately)
            .refreshable {
                store.load()
                // 给下拉刷新一点收尾时间，避免刚松手就瞬间弹回
                try? await Task.sleep(nanoseconds: 350_000_000)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - 顶部标题栏

    private func header(compact: Bool) -> some View {
        let logoSize: CGFloat = compact ? 44 : 52
        return HStack(alignment: .center, spacing: compact ? 10 : 14) {
            Image("Logo")
                .resizable()
                .frame(width: logoSize, height: logoSize)
                .clipShape(RoundedRectangle(cornerRadius: logoSize * 0.25, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text("壁纸引擎")
                    .font(.system(size: compact ? 22 : 26, weight: .bold))
                    .foregroundStyle(GlassTheme.textPrimary)
                Text("静态壁纸 · 只保留图片壁纸 · 已适配 iPad 10（2360×1640）")
                    .font(.footnote)
                    .foregroundStyle(GlassTheme.textSecondary)
                    .lineLimit(compact ? 2 : 1)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
    }

    // MARK: - 操作栏：连接电脑 / 添加图片 / 搜索（窄窗口自动折成两行）

    @ViewBuilder
    private func actionBar(compact: Bool) -> some View {
        if compact {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    connectButton
                    addButton
                    refreshButton
                    Spacer(minLength: 0)
                }
                searchField(expand: true)
            }
        } else {
            HStack(spacing: 10) {
                connectButton
                addButton
                refreshButton
                Spacer(minLength: 8)
                searchField(expand: false)
            }
        }
    }

    private var refreshButton: some View {
        Button {
            store.load()
        } label: {
            Image(systemName: "arrow.clockwise")
        }
        .buttonStyle(LiquidGlassButtonStyle(kind: .glass))
        .accessibilityLabel("刷新壁纸库")
    }

    private var connectButton: some View {
        Button {
            showPC = true
        } label: {
            Label("连接电脑", systemImage: "desktopcomputer")
        }
        .buttonStyle(LiquidGlassButtonStyle(kind: .primary))
    }

    private var addButton: some View {
        PhotosPicker(selection: $pickerItems, maxSelectionCount: 30, matching: .images) {
            Label(importing ? "正在导入…" : "添加图片", systemImage: "photo.on.rectangle.angled")
                .liquidGlassCapsule(kind: .glass)
        }
        .disabled(importing)
    }

    private func searchField(expand: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(GlassTheme.textSecondary)
            TextField("搜索标题、标签…", text: $store.query)
                .textFieldStyle(.plain)
                .foregroundStyle(GlassTheme.textPrimary)
                .frame(minWidth: 0, maxWidth: expand ? .infinity : 280)
                .autocorrectionDisabled(true)
                .textInputAutocapitalization(.never)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(GlassTheme.grayFill, in: Capsule(style: .continuous))
        .frame(maxWidth: expand ? .infinity : nil)
    }

    // MARK: - 筛选按钮（窄窗口可横向滑动，不会挤出屏幕）

    private var chipBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(filters) { opt in
                    Button {
                        store.filter = opt.id
                    } label: {
                        Label("\(opt.label) \(count(for: opt.id))", systemImage: opt.icon)
                    }
                    .buttonStyle(LiquidGlassButtonStyle(kind: store.filter == opt.id ? .tinted : .glass))
                }
            }
            .padding(.vertical, 1)
            .padding(.trailing, 2)
        }
        .animation(.spring(response: 0.30, dampingFraction: 0.82), value: store.filter)
        .sensoryFeedback(.selection, trigger: store.filter)
    }

    private var emptyView: some View {
        VStack(spacing: 12) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 46))
                .foregroundStyle(GlassTheme.textTertiary)
            Text("没有找到壁纸")
                .font(.headline)
                .foregroundStyle(GlassTheme.textPrimary)
            Text("换个筛选条件或搜索词试试；也可以点右上角「连接电脑」从电脑同步，或「添加图片」从相册导入。")
                .font(.footnote)
                .foregroundStyle(GlassTheme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 90)
        .liquidGlass(cornerRadius: 24, strength: 0.6)
    }

    private func count(for key: String) -> Int {
        switch key {
        case "builtin": return store.builtinCount
        case "synced": return store.syncedCount
        case "imported": return store.importedCount
        default: return store.items.count
        }
    }

    // MARK: - 从相册导入图片

    private func importPhotos(_ picks: [PhotosPickerItem]) {
        importing = true
        Task {
            let dir = LibraryStore.importedDir
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let stamp = Int(Date().timeIntervalSince1970)
            for (index, pick) in picks.enumerated() {
                if let data = try? await pick.loadTransferable(type: Data.self) {
                    let ext = pick.supportedContentTypes.first?.preferredFilenameExtension ?? "jpg"
                    let name = "import-\(stamp)-\(index).\(ext)"
                    try? data.write(to: dir.appendingPathComponent(name))
                }
            }
            await MainActor.run {
                importing = false
                pickerItems = []
                store.load()
            }
        }
    }
}

// MARK: - 卡片按压动画（轻微缩放，接近系统手感）

struct WallpaperCardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

// MARK: - 壁纸卡片（纯色扁平绘制：白底 + 极细描边，无阴影 / 无渐变 / 无实时模糊 —— 滚动最省 GPU）

struct WallpaperCard: View {
    let item: WallpaperItem
    @State private var thumb: UIImage?

    init(item: WallpaperItem) {
        self.item = item
        // 缓存里有缩略图就直接显示（同步查 NSCache），不再先画占位图再换图
        _thumb = State(initialValue: ResourceLocator.cachedThumbnail(for: item, maxPixel: 520))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear
                .aspectRatio(2360.0 / 1640.0, contentMode: .fit)
                .overlay(
                    Group {
                        if let ui = thumb {
                            Image(uiImage: ui)
                                .resizable()
                                .scaledToFill()
                        } else {
                            ZStack {
                                Color(red: 0.925, green: 0.935, blue: 0.955)
                                Image(systemName: "photo")
                                    .font(.system(size: 28))
                                    .foregroundStyle(Color.black.opacity(0.18))
                            }
                        }
                    }
                )
                .clipped()
                .overlay(alignment: .topLeading) {
                    HStack(spacing: 4) {
                        Image(systemName: badgeIcon)
                            .font(.system(size: 10, weight: .bold))
                        Text(item.badgeText)
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(badgeColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(badgeColor.opacity(0.14), in: Capsule())
                    .padding(8)
                }

            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(GlassTheme.textPrimary)
                    .lineLimit(1)
                Text(item.metaText)
                    .font(.system(size: 12))
                    .foregroundStyle(GlassTheme.textSecondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color.white.opacity(0.86))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(GlassTheme.hairline, lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .task(id: item.id) {
            if thumb == nil {
                let img = await ResourceLocator.thumbnailAsync(for: item, maxPixel: 520)
                if !Task.isCancelled, let img = img { thumb = img }
            }
        }
    }

    private var badgeIcon: String {
        if item.isLocal { return "photo.fill" }
        if item.isSynced { return "desktopcomputer" }
        return "ipad"
    }

    private var badgeColor: Color {
        if item.isLocal { return GlassTheme.orange }
        if item.isSynced { return GlassTheme.green }
        return GlassTheme.blue
    }
}