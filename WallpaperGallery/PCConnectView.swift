import SwiftUI
import Foundation
import Darwin

/// 找到的电脑
struct FoundPC: Identifiable, Hashable, Sendable {
    var id: String { host + ":" + String(port) }
    let host: String
    let name: String
    let port: Int
    let count: Int
}

/// 记住上次成功连上的电脑（下次打开直接先试它）
enum PCLastHost {
    private static let key = "weipad.lastpc"

    static func save(_ pc: FoundPC) {
        UserDefaults.standard.set("\(pc.host):\(pc.port)", forKey: key)
    }

    static var saved: (host: String, port: Int)? {
        guard let s = UserDefaults.standard.string(forKey: key) else { return nil }
        let parts = s.split(separator: ":")
        guard let h = parts.first, !h.isEmpty else { return nil }
        let p = parts.count > 1 ? (Int(parts[1]) ?? 8765) : 8765
        return (String(h), p)
    }
}

/// 局域网发现。
/// 说明：iPadOS 不允许普通 App 发 UDP 广播（需要苹果单独审批的多播网络权限，免费签名拿不到），
/// 所以这里不用广播，改成「看本机在哪个网段 → 并发逐个探测这个网段里 8765 端口的电脑助手」。
/// 全部是普通的单播 TCP/HTTP 请求，只需要用户在弹窗里点一次「允许访问本地网络」，和官方 App 的自动发现体验一致。
enum PCNet {
    /// 本机所有活跃的 IPv4 网卡 (ip, 子网掩码)
    static func localIPv4() -> [(ip: String, mask: String)] {
        var result: [(ip: String, mask: String)] = []
        var addrs: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addrs) == 0 else { return result }
        defer { freeifaddrs(addrs) }
        var ptr = addrs
        while let p = ptr {
            let ifa = p.pointee
            if let sa = ifa.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET) {
                let flags = Int32(ifa.ifa_flags)
                let up = (flags & IFF_UP) != 0
                let loop = (flags & IFF_LOOPBACK) != 0
                if up && !loop {
                    var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    if getnameinfo(sa, socklen_t(sa.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                        let ip = String(cString: host)
                        var m = "255.255.255.0"
                        if let ma = ifa.ifa_netmask, ma.pointee.sa_family == UInt8(AF_INET) {
                            var mb = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                            if getnameinfo(ma, socklen_t(ma.pointee.sa_len), &mb, socklen_t(mb.count), nil, 0, NI_NUMERICHOST) == 0 {
                                m = String(cString: mb)
                            }
                        }
                        result.append((ip, m))
                    }
                }
            }
            ptr = ifa.ifa_next
        }
        return result
    }

    static func ipToUInt32(_ s: String) -> UInt32? {
        var out: UInt32 = 0
        var count = 0
        for part in s.split(separator: ".") {
            guard let v = UInt32(part), v <= 255 else { return nil }
            out = (out << 8) | v
            count += 1
        }
        return count == 4 ? out : nil
    }

    static func uint32ToIP(_ v: UInt32) -> String {
        return "\((v >> 24) & 255).\((v >> 16) & 255).\((v >> 8) & 255).\(v & 255)"
    }

    /// 生成同一网段里值得探测的地址。
    /// 常规家庭路由 / 手机热点都是 /24（254 个地址）；如果碰到 /16 这种大网段，只扫本机所在的 /24。
    static func candidateHosts() -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for nic in localIPv4() {
            guard let ip = ipToUInt32(nic.ip), let mask = ipToUInt32(nic.mask), mask != 0 else { continue }
            // 跳过 169.254.x.x（awdl 等苹果私有接口）和 /32 点对点地址
            if (ip & 0xFFFF0000) == 0xA9FE0000 { continue }
            if mask == 0xFFFFFFFF { continue }
            let hostBits = ~mask
            let useMask: UInt32 = (hostBits > 0x3FF) ? 0xFFFFFF00 : mask
            let base = ip & useMask
            let bcast = base | ~useMask
            var v = base &+ 1
            while v < bcast {
                if v != ip {
                    let s = uint32ToIP(v)
                    if !seen.contains(s) { seen.insert(s); out.append(s) }
                }
                if v == UInt32.max { break }
                v = v &+ 1
            }
        }
        return out
    }

    static func makeSession(timeout: TimeInterval) -> URLSession {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = timeout
        cfg.timeoutIntervalForResource = timeout + 2.0
        cfg.waitsForConnectivity = false
        cfg.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        cfg.httpMaximumConnectionsPerHost = 4
        cfg.httpShouldUsePipelining = false
        return URLSession(configuration: cfg)
    }

    /// 探测一个地址：是不是「壁纸引擎电脑助手」（看 /api/ping 返回的 app 字段）
    static func probe(host: String, port: Int = 8765, session: URLSession, timeout: TimeInterval = 1.0) async -> FoundPC? {
        guard let url = URL(string: "http://\(host):\(port)/api/ping") else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = timeout
        req.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        do {
            let (data, resp) = try await session.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200,
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  (obj["app"] as? String) == "weipad" else { return nil }
            return FoundPC(
                host: host,
                name: (obj["name"] as? String) ?? "电脑",
                port: (obj["port"] as? Int) ?? port,
                count: (obj["count"] as? Int) ?? 0
            )
        } catch {
            return nil
        }
    }

    /// 单次探测（自己建 session 并收尾）
    static func probeOnce(host: String, port: Int = 8765, timeout: TimeInterval = 1.0) async -> FoundPC? {
        let s = makeSession(timeout: timeout)
        defer { s.invalidateAndCancel() }
        return await probe(host: host, port: port, session: s, timeout: timeout)
    }

    /// 并发扫描整个网段（每批 64 个地址同时探测），找到电脑就停
    static func scan(port: Int = 8765, timeout: TimeInterval = 1.0) async -> [FoundPC] {
        let hosts = candidateHosts()
        guard !hosts.isEmpty else { return [] }
        let session = makeSession(timeout: timeout)
        defer { session.invalidateAndCancel() }
        let batch = 64
        var found: [FoundPC] = []
        var index = 0
        while index < hosts.count {
            let slice = Array(hosts[index..<min(index + batch, hosts.count)])
            index += batch
            await withTaskGroup(of: FoundPC?.self) { group in
                for h in slice {
                    group.addTask { await probe(host: h, port: port, session: session, timeout: timeout) }
                }
                for await r in group {
                    if let pc = r, !found.contains(where: { $0.host == pc.host }) {
                        found.append(pc)
                    }
                }
            }
            if !found.isEmpty { break }
        }
        return found
    }
}

/// 电脑连接器：自动搜索 → 同步壁纸清单与图片
final class PCConnector: ObservableObject {
    enum Phase: Equatable { case idle, searching, syncing, finished, failed }

    @Published var phase: Phase = .idle
    @Published var message: String = ""
    @Published var found: FoundPC?
    @Published var done = 0
    @Published var total = 0

    private let store: LibraryStore

    init(store: LibraryStore) {
        self.store = store
    }

    func start() {
        if phase == .searching || phase == .syncing { return }
        phase = .searching
        found = nil
        message = "正在同一个 WiFi 下搜索电脑…\n（第一次用如果弹出「查找并连接本地网络上的设备」，请点「允许」）"
        Task { [weak self] in
            guard let self = self else { return }

            // ① 先试上次连过的电脑（最快；换了 WiFi 会自然失败，继续往下扫）
            if let last = PCLastHost.saved {
                if let pc = await PCNet.probeOnce(host: last.host, port: last.port, timeout: 1.2) {
                    await self.finishFind(pc)
                    return
                }
            }

            let hosts = PCNet.candidateHosts()
            if hosts.isEmpty {
                await MainActor.run {
                    self.phase = .failed
                    self.message = "iPad 好像还没连 WiFi。请先让 iPad 和电脑连上同一个 WiFi / 手机热点，然后再点「重试」。"
                }
                return
            }

            // ② 预热：等系统弹出「本地网络」权限提示（给用户最多 8 秒点「允许」）
            if let first = hosts.first {
                _ = await PCNet.probeOnce(host: first, port: 8765, timeout: 8.0)
            }
            await MainActor.run {
                self.message = "正在扫描同一 WiFi 下的 \(hosts.count) 个地址…"
            }

            // ③ 扫描本网段
            let pcs = await PCNet.scan(port: 8765, timeout: 1.0)
            if let pc = pcs.first {
                await self.finishFind(pc)
            } else {
                await MainActor.run {
                    self.phase = .failed
                    self.message = "没有找到电脑。请检查：\n① 电脑上已经双击打开「启动电脑助手」（黑色窗口还开着）\n② iPad 和电脑连的是同一个 WiFi 或同一个手机热点（校园网/公司网常常不允许设备互访，可以改用手机热点）\n③ 到 iPad「设置 → 隐私与安全性 → 本地网络」确认「壁纸引擎」的开关是打开的\n\n然后点「重试」；还是不行，可以在下面手动输入电脑窗口里显示的地址。"
                }
            }
        }
    }

    @MainActor
    private func finishFind(_ pc: FoundPC) async {
        self.found = pc
        self.message = "找到电脑「\(pc.name)」，开始同步…"
        await self.sync(pc: pc)
    }

    func connectManual(_ text: String) {
        var cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        cleaned = cleaned.replacingOccurrences(of: "http://", with: "")
        cleaned = cleaned.replacingOccurrences(of: "https://", with: "")
        if let slash = cleaned.firstIndex(of: "/") {
            cleaned = String(cleaned[..<slash])
        }
        let parts = cleaned.split(separator: ":")
        guard let host = parts.first, !host.isEmpty else {
            phase = .failed
            message = "地址格式不对，应该像这样：192.168.43.5:8765"
            return
        }
        let port = parts.count > 1 ? (Int(parts[1]) ?? 8765) : 8765
        let pc = FoundPC(host: String(host), name: "电脑", port: port, count: 0)
        found = pc
        phase = .syncing
        message = "正在连接 \(pc.host):\(pc.port) …"
        Task { await self.sync(pc: pc) }
    }

    func sync(pc: FoundPC) async {
        await MainActor.run {
            self.phase = .syncing
            self.done = 0
            self.total = 0
            self.message = "正在读取电脑上的壁纸清单…"
        }
        let session: URLSession = {
            let cfg = URLSessionConfiguration.ephemeral
            cfg.timeoutIntervalForRequest = 15
            cfg.timeoutIntervalForResource = 600
            return URLSession(configuration: cfg)
        }()
        do {
            guard let listURL = URL(string: "http://\(pc.host):\(pc.port)/api/list") else { throw URLError(.badURL) }
            let (data, resp) = try await session.data(from: listURL)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            let remote = try JSONDecoder().decode([WallpaperItem].self, from: data)

            let fm = FileManager.default
            let dir = LibraryStore.syncedDir
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            let manifestURL = dir.appendingPathComponent("manifest.json")

            let builtinIds: Set<String> = await MainActor.run {
                Set(self.store.items.filter { $0.isBuiltin }.map { $0.id })
            }
            var merged: [WallpaperItem] = []
            if let d = try? Data(contentsOf: manifestURL),
               let dec = try? JSONDecoder().decode([WallpaperItem].self, from: d) {
                // 内置壁纸（已随 App 打包的）不再放进「电脑同步」，文件还在的才保留
                merged = dec.filter { !builtinIds.contains($0.id) && fm.fileExists(atPath: dir.appendingPathComponent(($0.path as NSString).lastPathComponent).path) }
            }
            var haveIds = Set(merged.map { $0.id })
            let imageItems = remote.filter { $0.kind == "image" }
            await MainActor.run {
                self.total = imageItems.count
                self.done = 0
            }

            var added = 0
            for it in imageItems {
                await MainActor.run { self.message = "正在同步壁纸 \(self.done + 1) / \(self.total)…" }
                if !builtinIds.contains(it.id) && !haveIds.contains(it.id) {
                    let name = (it.path as NSString).lastPathComponent
                    if let imgURL = URL(string: "http://\(pc.host):\(pc.port)/\(it.path)"),
                       let (d, r) = try? await session.data(from: imgURL),
                       (r as? HTTPURLResponse)?.statusCode == 200,
                       d.count > 4000 {
                        try? d.write(to: dir.appendingPathComponent(name), options: .atomic)
                        let newItem = WallpaperItem(
                            id: it.id, title: it.title, kind: "image", path: "Synced/" + name,
                            tags: it.tags, desc: it.desc, workshopID: it.workshopID,
                            width: it.width, height: it.height
                        )
                        merged.append(newItem)
                        haveIds.insert(it.id)
                        added += 1
                    }
                }
                await MainActor.run { self.done += 1 }
            }

            // 按电脑清单的顺序（电脑端 Wallpaper Engine「订阅日期」从新到旧）重排已同步的壁纸，新下载的排在最前面
            var orderIdx: [String: Int] = [:]
            for (i, it) in imageItems.enumerated() where orderIdx[it.id] == nil { orderIdx[it.id] = i }
            merged.sort { (orderIdx[$0.id] ?? Int.max) < (orderIdx[$1.id] ?? Int.max) }

            if let out = try? JSONEncoder().encode(merged) {
                try? out.write(to: manifestURL, options: .atomic)
            }
            PCLastHost.save(pc)
            await MainActor.run {
                self.store.load()
                self.phase = .finished
                self.message = added > 0
                    ? "同步完成！新增 \(added) 张电脑壁纸，已放进「电脑同步」分类。"
                    : "已是最新：电脑上的 \(self.total) 张壁纸 iPad 里全都有，不需要重复下载。"
            }
        } catch {
            await MainActor.run {
                self.phase = .failed
                self.message = "连接失败：\(error.localizedDescription)\n请确认电脑助手的窗口还开着，并且和 iPad 连的是同一个 WiFi / 热点。"
            }
        }
    }
}

// MARK: - 「连接电脑」弹窗界面

struct PCConnectView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: LibraryStore
    @StateObject private var connector: PCConnector
    @State private var manual = ""

    init(store: LibraryStore) {
        _store = ObservedObject(wrappedValue: store)
        _connector = StateObject(wrappedValue: PCConnector(store: store))
    }

    var body: some View {
        ZStack {
            LiquidBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        Text("连接电脑")
                            .font(.system(size: 26, weight: .bold))
                            .foregroundStyle(GlassTheme.textPrimary)
                        Spacer()
                        Button("完成") { dismiss() }
                            .buttonStyle(LiquidGlassButtonStyle(kind: .plain))
                    }

                    // 推荐方式：数据线 + 电脑后台静默写入（不弹窗、不重装 App）
                    VStack(alignment: .leading, spacing: 10) {
                        Label("数据线一键更新（推荐，不用 WiFi）", systemImage: "cable.connector")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(GlassTheme.textPrimary)
                        stepRow(1, "用数据线把 iPad 连到电脑并解锁屏幕（首次连接点「信任」）。")
                        stepRow(2, "在电脑上双击「一键更新到iPad」，等十几秒。全程不弹窗口、不显示任何壁纸画面。")
                        stepRow(3, "回到 App：从后台切回来会自动刷新；如果 App 一直开在前台，点刷新按钮或往下拉一下列表。「电脑同步」分类里就是新壁纸。")
                        Text("只有首次升级到 v6.5 需要装一次这个版本；以后在电脑上下载新壁纸，都只要插线双击，不用再重装 App。")
                            .font(.footnote)
                            .foregroundStyle(GlassTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .liquidGlass(cornerRadius: 22, tint: GlassTheme.green)

                    // 步骤
                    VStack(alignment: .leading, spacing: 12) {
                        Text("或者：同一个 WiFi 无线同步（旧方式）")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(GlassTheme.textPrimary)
                        stepRow(1, "在电脑上打开「壁纸引擎电脑助手」文件夹，双击「启动壁纸引擎助手」，按 1（开始同步 / 等待 iPad 连接）。会弹出一个黑色窗口，别关它。")
                        stepRow(2, "确认 iPad 和电脑连的是同一个 WiFi / 手机热点。")
                        stepRow(3, "点下面的「查找电脑」。App 会自动扫描同一个 WiFi 下的电脑，找到后自动把电脑上转换好的 iPad 尺寸壁纸同步进来。")
                        stepRow(4, "第一次点「查找电脑」时，iPad 会弹窗问「是否允许查找并连接本地网络上的设备」，请点「允许」。")
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .liquidGlass(cornerRadius: 22)

                    // 状态
                    VStack(alignment: .leading, spacing: 12) {
                        statusView
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .liquidGlass(cornerRadius: 22, tint: Color(red: 0.25, green: 0.5, blue: 1.0))

                    HStack(spacing: 12) {
                        Button {
                            connector.start()
                        } label: {
                            Label(connector.phase == .failed ? "重试" : "查找电脑", systemImage: "wifi")
                        }
                        .buttonStyle(LiquidGlassButtonStyle(kind: .primary))
                        .disabled(connector.phase == .searching || connector.phase == .syncing)

                        Text("电脑上已同步 \(store.syncedCount) 张 · 内置 \(store.builtinCount) 张")
                            .font(.footnote)
                            .foregroundStyle(GlassTheme.textSecondary)
                    }

                    // 手动输入地址（自动找不到时兜底）
                    VStack(alignment: .leading, spacing: 10) {
                        Text("自动查找不到？在电脑助手的菜单里按 4 放行防火墙（会弹管理员确认，点「是」），或者手动输入电脑窗口里显示的地址：")
                            .font(.footnote)
                            .foregroundStyle(GlassTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 10) {
                            TextField("例如 192.168.43.5:8765", text: $manual)
                                .textFieldStyle(.plain)
                                .foregroundStyle(GlassTheme.textPrimary)
                                .keyboardType(.URL)
                                .autocorrectionDisabled(true)
                                .textInputAutocapitalization(.never)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 10)
                                .background(GlassTheme.grayFill, in: Capsule(style: .continuous))
                            Button("连接") {
                                connector.connectManual(manual)
                            }
                            .buttonStyle(LiquidGlassButtonStyle(kind: .tinted))
                            .disabled(manual.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .liquidGlass(cornerRadius: 22, strength: 0.7)
                }
                .padding(24)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .preferredColorScheme(.light)
        .onAppear {
            if connector.phase == .idle {
                connector.start()
            }
        }
    }

    @ViewBuilder
    private var statusView: some View {
        switch connector.phase {
        case .idle:
            Text("准备就绪，点「查找电脑」开始")
                .font(.subheadline)
                .foregroundStyle(GlassTheme.textPrimary)
        case .searching:
            HStack(spacing: 12) {
                ProgressView()
                    .tint(GlassTheme.blue)
                Text(connector.message)
                    .font(.subheadline)
                    .foregroundStyle(GlassTheme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        case .syncing:
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    ProgressView()
                        .tint(GlassTheme.blue)
                    Text(connector.message)
                        .font(.subheadline)
                        .foregroundStyle(GlassTheme.textPrimary)
                }
                if connector.total > 0 {
                    ProgressView(value: Double(connector.done), total: Double(max(connector.total, 1)))
                        .tint(GlassTheme.blue)
                    Text("\(connector.done) / \(connector.total)")
                        .font(.caption)
                        .foregroundStyle(GlassTheme.textSecondary)
                }
            }
        case .finished:
            HStack(spacing: 10) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(GlassTheme.green)
                Text(connector.message)
                    .font(.subheadline)
                    .foregroundStyle(GlassTheme.textPrimary)
            }
        case .failed:
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(GlassTheme.orange)
                    Text("没有连上")
                        .font(.headline)
                        .foregroundStyle(GlassTheme.textPrimary)
                }
                Text(connector.message)
                    .font(.subheadline)
                    .foregroundStyle(GlassTheme.textPrimary.opacity(0.86))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func stepRow(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(Circle().fill(GlassTheme.blue))
            Text(text)
                .font(.system(size: 15))
                .foregroundStyle(GlassTheme.textPrimary.opacity(0.88))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}