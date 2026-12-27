import SwiftUI
import UIKit

/// 全屏壁纸浏览器：左右滑动切换、轮播、铺满/完整、保存到相册（先弹「确定 / 取消」确认框）
struct Viewer: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: LibraryStore

    @State private var index: Int
    @State private var controlsVisible = true
    @State private var fitContain = true
    @State private var slideshow = false
    @State private var showInfo = false
    @State private var showSaved = false
    // v6：保存前先确认（确定 = 蓝，取消 = 红）
    @State private var showSaveConfirm = false
    @State private var pendingSave: WallpaperItem?
    @State private var hideTask: Task<Void, Never>?

    private let slideTimer = Timer.publish(every: 60, on: .main, in: .common).autoconnect()

    init(store: LibraryStore, startItem: WallpaperItem) {
        _store = ObservedObject(wrappedValue: store)
        let list = store.filteredItems
        let start = list.firstIndex(of: startItem) ?? 0
        _index = State(initialValue: start)
    }

    private var items: [WallpaperItem] { store.filteredItems }
    private var current: WallpaperItem? { items.indices.contains(index) ? items[index] : nil }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if items.isEmpty {
                Text("没有可显示的壁纸")
                    .foregroundStyle(.white.opacity(0.7))
            } else {
                TabView(selection: $index) {
                    ForEach(Array(items.indices), id: \.self) { i in
                        ImagePage(item: items[i], contain: fitContain) {
                            toggleControls()
                        }
                        .tag(i)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .ignoresSafeArea()
            }

            controlsLayer

            saveConfirmLayer
        }
        .background(Color.black)
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .tint(GlassTheme.blue)
        .preferredColorScheme(.light)
        .onAppear { scheduleHide() }
        .onChange(of: index) { _, _ in
            fitContain = true
            controlsVisible = true
            scheduleHide()
        }
        .onReceive(slideTimer) { _ in
            guard slideshow, items.count > 1 else { return }
            index = (index + 1) % items.count
        }
        .sheet(isPresented: $showInfo) { infoSheet }
        .alert("已保存到相册", isPresented: $showSaved) {
            Button("知道了", role: .cancel) { }
        } message: {
            Text("这张图是按 iPad 10 屏幕比例（2360×1640）完整渲染的，画面没有裁切。\n到「设置 → 墙纸 → 添加新墙纸 → 照片」选中它后：在预览界面双指捏合把图片缩到完整显示，并点右下角「…」打开「延展墙纸」、关闭「透视缩放」，系统就不会再放大裁边了。")
        }
    }

    // MARK: - 控制层

    @ViewBuilder
    private var controlsLayer: some View {
        VStack(spacing: 0) {
            if controlsVisible {
                topBar
            }
            Spacer(minLength: 0)
            if controlsVisible {
                bottomBar
            }
        }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            Button {
                dismiss()
            } label: {
                Label("返回", systemImage: "chevron.left")
            }
            .buttonStyle(LiquidGlassButtonStyle(kind: .overlay))

            VStack(alignment: .leading, spacing: 2) {
                Text(current?.title ?? "")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                if let c = current, !c.metaText.isEmpty {
                    Text(c.metaText)
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.72))
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            Button {
                showInfo = true
            } label: {
                Image(systemName: "info.circle")
            }
            .buttonStyle(LiquidGlassButtonStyle(kind: .overlay))
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 26)
        .background(
            LinearGradient(
                colors: [Color.black.opacity(0.66), Color.black.opacity(0.0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .top)
        )
    }

    // 全屏预览底栏：横屏 / 竖屏都能放下就排成一行；窗口很窄（分屏、小窗）时自动折成两行，不会挤出屏幕或把按钮压扁
    private var bottomBar: some View {
        ViewThatFits(in: .horizontal) {
            bottomBarRow(compact: false)
            bottomBarRow(compact: true)
        }
        .padding(.horizontal, 16)
        .padding(.top, 24)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity)
        .background(
            LinearGradient(
                colors: [Color.black.opacity(0.0), Color.black.opacity(0.66)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .bottom)
        )
    }

    @ViewBuilder
    private func bottomBarRow(compact: Bool) -> some View {
        if compact {
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    prevButton
                    nextButton
                }
                HStack(spacing: 10) {
                    fitButton
                    slideshowButton
                    if let c = current {
                        saveButton(c)
                    }
                }
            }
        } else {
            HStack(spacing: 10) {
                prevButton
                fitButton
                slideshowButton
                nextButton
                if let c = current {
                    saveButton(c)
                }
            }
        }
    }

    private var prevButton: some View {
        Button {
            go(-1)
        } label: {
            Label("上一个", systemImage: "chevron.left")
        }
        .buttonStyle(LiquidGlassButtonStyle(kind: .overlay))
    }

    private var nextButton: some View {
        Button {
            go(1)
        } label: {
            Label("下一个", systemImage: "chevron.right")
        }
        .buttonStyle(LiquidGlassButtonStyle(kind: .overlay))
    }

    private var fitButton: some View {
        Button {
            fitContain.toggle()
            scheduleHide()
        } label: {
            Label(
                fitContain ? "画面：完整" : "画面：铺满",
                systemImage: fitContain ? "rectangle.inset.filled" : "rectangle.fill"
            )
        }
        .buttonStyle(LiquidGlassButtonStyle(kind: fitContain ? .overlayActive : .overlay))
    }

    private var slideshowButton: some View {
        Button {
            slideshow.toggle()
            scheduleHide()
        } label: {
            Label(
                slideshow ? "轮播：60秒" : "轮播：关",
                systemImage: "clock.arrow.circlepath"
            )
        }
        .buttonStyle(LiquidGlassButtonStyle(kind: slideshow ? .overlayActive : .overlay))
    }

    private func saveButton(_ c: WallpaperItem) -> some View {
        Button {
            requestSave(c)
        } label: {
            Label("保存到相册", systemImage: "square.and.arrow.down")
        }
        .buttonStyle(LiquidGlassButtonStyle(kind: .primary))
    }

    // MARK: - 保存确认框（iOS 18 系统弹窗样式：毛玻璃圆角卡片 + 标题/说明居中 + 上下两行按钮 + 细分割线）
    // 确定 = 系统蓝字（加粗，默认按钮），取消 = 系统红字；不再用大块实心红/蓝按钮。

    @ViewBuilder
    private var saveConfirmLayer: some View {
        if showSaveConfirm, let target = pendingSave {
            ZStack {
                Color.black.opacity(0.34)
                    .ignoresSafeArea()
                    .onTapGesture { cancelSave() }

                VStack(spacing: 0) {
                    VStack(spacing: 5) {
                        Text("保存到相册？")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(GlassTheme.textPrimary)
                        Text("把「\(target.title)」保存到 iPad 相册。\n保存后到「设置 → 墙纸」里就能换上。")
                            .font(.system(size: 13))
                            .foregroundStyle(GlassTheme.textSecondary)
                            .multilineTextAlignment(.center)
                            .lineLimit(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 20)
                    .padding(.bottom, 16)

                    Rectangle()
                        .fill(GlassTheme.separator)
                        .frame(height: 0.5)

                    AlertRowButton(title: "确定", color: GlassTheme.blue, weight: .semibold) {
                        confirmSave(target)
                    }

                    Rectangle()
                        .fill(GlassTheme.separator)
                        .frame(height: 0.5)

                    AlertRowButton(title: "取消", color: GlassTheme.red, weight: .regular) {
                        cancelSave()
                    }
                }
                .frame(maxWidth: 340)
                .background(
                    ZStack {
                        RoundedRectangle(cornerRadius: 30, style: .continuous).fill(.ultraThinMaterial)
                        RoundedRectangle(cornerRadius: 30, style: .continuous).fill(Color.white.opacity(0.52))
                    }
                )
                .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.40), lineWidth: 0.8)
                )
                .shadow(color: Color.black.opacity(0.22), radius: 36, x: 0, y: 16)
                .padding(.horizontal, 40)
            }
            .transition(.opacity.combined(with: .scale(scale: 1.06)))
            .zIndex(20)
        }
    }

    // MARK: - 详情弹窗

    private var infoSheet: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let c = current {
                    Text(c.title)
                        .font(.title3.bold())
                        .foregroundStyle(GlassTheme.textPrimary)
                    Text(subTitle(for: c))
                        .font(.subheadline)
                        .foregroundStyle(GlassTheme.textSecondary)
                    if let d = c.desc, !d.isEmpty {
                        Text(d)
                            .font(.subheadline)
                            .foregroundStyle(GlassTheme.textSecondary)
                    }
                    if let tags = c.tags, !tags.isEmpty {
                        Text(tags.joined(separator: "  ·  "))
                            .font(.footnote)
                            .foregroundStyle(GlassTheme.textTertiary)
                    }
                    Text("点按画面可以隐藏 / 显示控制栏；左右滑动切换壁纸；默认「完整」显示整个画面不裁剪，点「画面」可切到铺满全屏。\n「保存到相册」会先弹出确认框，点「确定」才会保存；保存后到 iPad「设置 → 墙纸 → 添加新墙纸 → 照片」里选中该图，在预览界面双指缩小到完整显示、打开「延展墙纸」并关闭「透视缩放」，就不会被系统放大裁边。")
                        .font(.footnote)
                        .foregroundStyle(GlassTheme.textSecondary)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(GlassTheme.blue.opacity(0.09))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.9), lineWidth: 1)
                        )
                    Button {
                        showInfo = false
                        let target = c
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                            requestSave(target)
                        }
                    } label: {
                        Label("保存到相册", systemImage: "square.and.arrow.down")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                    }
                    .buttonStyle(LiquidGlassButtonStyle(kind: .primary))
                    .controlSize(.large)
                }
            }
            .padding(22)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.light)
    }

    private func subTitle(for item: WallpaperItem) -> String {
        var parts: [String] = [item.badgeText]
        let s = item.sizeText
        if !s.isEmpty { parts.append(s) }
        if let wid = item.workshopID, !wid.isEmpty { parts.append("创意工坊 \(wid)") }
        return parts.joined(separator: " · ")
    }

    // MARK: - 操作

    private func go(_ delta: Int) {
        guard items.count > 1 else { return }
        let n = items.count
        index = ((index + delta) % n + n) % n
    }

    private func toggleControls() {
        controlsVisible.toggle()
        if controlsVisible {
            scheduleHide()
        } else {
            hideTask?.cancel()
        }
    }

    private func scheduleHide() {
        hideTask?.cancel()
        hideTask = Task {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if Task.isCancelled { return }
            await MainActor.run {
                withAnimation(.easeOut(duration: 0.2)) {
                    controlsVisible = false
                }
            }
        }
    }

    /// 点「保存到相册」：只弹确认框，不直接写入相册
    private func requestSave(_ item: WallpaperItem) {
        hideTask?.cancel()
        pendingSave = item
        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
            showSaveConfirm = true
        }
    }

    private func cancelSave() {
        withAnimation(.easeOut(duration: 0.18)) {
            showSaveConfirm = false
            pendingSave = nil
        }
        scheduleHide()
    }

    private func confirmSave(_ item: WallpaperItem) {
        withAnimation(.easeOut(duration: 0.18)) {
            showSaveConfirm = false
            pendingSave = nil
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
            saveToPhotos(item)
        }
    }

    private func saveToPhotos(_ item: WallpaperItem) {
        guard let image = ResourceLocator.uiImage(for: item) else { return }
        UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
        showSaved = true
    }
}

// MARK: - 图片页面（默认完整显示不裁剪；铺满 / 完整切换；后台线程解码大图）

struct ImagePage: View {
    let item: WallpaperItem
    let contain: Bool
    let onTap: () -> Void

    @State private var fullImage: UIImage?
    @State private var preview: UIImage?

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                if let ui = fullImage {
                    if contain {
                        // 完整显示：整张图等比缩放到屏幕内，一点不裁（纯黑底，不再叠加模糊层，翻页更省 GPU）
                        Image(uiImage: ui)
                            .resizable()
                            .scaledToFit()
                            .frame(width: geo.size.width, height: geo.size.height)
                    } else {
                        Image(uiImage: ui)
                            .resizable()
                            .scaledToFill()
                            .frame(width: geo.size.width, height: geo.size.height)
                            .clipped()
                    }
                } else if let pv = preview {
                    // 大图还在后台解码：先显示小预览（不做实时模糊），几乎瞬间出现
                    if contain {
                        Image(uiImage: pv)
                            .resizable()
                            .scaledToFit()
                            .frame(width: geo.size.width, height: geo.size.height)
                    } else {
                        Image(uiImage: pv)
                            .resizable()
                            .scaledToFill()
                            .frame(width: geo.size.width, height: geo.size.height)
                            .clipped()
                    }
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: "photo")
                            .font(.system(size: 46))
                            .foregroundStyle(.white.opacity(0.3))
                        Text("加载中…")
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.6))
                    }
                }
            }
        }
        .background(Color.black)
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture { onTap() }
        .animation(.easeInOut(duration: 0.22), value: contain)
        .task(id: item.id) {
            if preview == nil {
                preview = await ResourceLocator.thumbnailAsync(for: item, maxPixel: 480)
            }
            if fullImage == nil {
                let img = await ResourceLocator.fullImageAsync(for: item)
                if !Task.isCancelled {
                    withAnimation(.easeOut(duration: 0.15)) { fullImage = img }
                }
            }
        }
    }
}

// MARK: - iOS 18 系统弹窗里的按钮行（整行可点、文字居中；按下时整行轻微加深，像系统 alert 一样）

struct AlertRowButton: View {
    let title: String
    let color: Color
    var weight: Font.Weight = .regular
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 17, weight: weight))
                .foregroundStyle(color)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .contentShape(Rectangle())
        }
        .buttonStyle(AlertRowButtonStyle())
    }
}

struct AlertRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Color.black.opacity(configuration.isPressed ? 0.07 : 0.0))
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}