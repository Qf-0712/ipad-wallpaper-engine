# 壁纸引擎 · iPad 端（公开体验版）

**iPad 原生 SwiftUI 静态壁纸 App + Windows 电脑助手（USB 一键更新壁纸库）**

> ⚠️ **重要声明（请先阅读）**：本项目仅供个人学习、研究与技术交流，**严禁用于任何违法违规用途**。本项目与 Wallpaper Engine、Valve、Steam、Apple、Microsoft 等无任何隶属、合作、赞助或背书关系。完整条款见 [DISCLAIMER.md](DISCLAIMER.md)（免责声明与合规使用承诺）。

---

## 一、下载与体验（普通用户）

前往 **[Releases](https://github.com/Qf-0712/ipad-wallpaper-engine/releases/latest)** 下载唯一附件：

**`WallpaperEngine-iPad-Public-v6.5.0.exe`**

这是一个 **7-Zip 自解压包**（不是安装程序，不会写注册表、不会在桌面创建快捷方式）：

1. 双击下载的 `.exe`，选择/确认一个解压目录，点「提取」即可看到解压后的全部内容；
2. 解压后主要包含：
   - `WallpaperGallery.ipa` —— 未签名的 iPad 原生 App 安装包（v6.5.0 / build 12，内置 8 张原创抽象示例壁纸）
   - `WallpaperGallery.ipa.sha256` —— IPA 校验值
   - `电脑助手\` —— Windows 电脑助手（`启动壁纸引擎助手.bat`、`一键更新到iPad.bat`、`工具\ipad_sync.exe`、4 张原创「电脑同步示例」壁纸）
   - `使用说明.txt` / `使用说明.html` —— 图文步骤说明
   - `免责声明.txt`（以及本仓库的 `DISCLAIMER.md` 副本）
3. 用 **Sideloadly**（或你自己的合法签名方式）把 `WallpaperGallery.ipa` 侧载到你**自有**的 iPad 上（需要自备 Apple ID；免费 Apple ID 签名 7 天有效，过期后重新签名即可）；仅限自有设备安装、测试，**不得分发、转售或商业使用**；
4. 打开 iPad 上的「壁纸引擎」即可体验 8 张内置原创壁纸；想看「电脑同步」效果：在 Windows 上运行 `电脑助手\一键更新到iPad.bat`（没有安装 Wallpaper Engine 时会使用随包附带的 4 张原创「电脑同步示例」壁纸演示 USB 写入流程）。

> **Windows SmartScreen 提示**：本项目为个人开源项目，没有购买商业代码签名证书，首次运行自解压 exe 时 Windows 可能弹出「Windows 已保护你的电脑」。请先核对 Release 页面公布的 SHA-256 校验值；确认一致后点「更多信息 → 仍要运行」。拒绝接受风险请勿运行并删除文件。

> **版权与内容**：公开仓库和发布包**不包含任何第三方壁纸、成人内容或受版权保护的角色/图片素材**；仅含 12 张由程序生成的原创抽象示例壁纸（8 张内置 + 4 张电脑同步示例，CC0 公有领域贡献）。你自己导入、转换或同步的任何壁纸/图片，须确保拥有合法权利并自行承担全部责任。

---

## 二、这个项目能做什么

### 1）iPad 原生 App「壁纸引擎」（SwiftUI，iOS/iPadOS 17+，适配 iPadOS 26 旋转/分屏）

- 「内置」：8 张原创抽象示例壁纸（`sample-001` ~ `sample-008`），离线可用；
- 「电脑同步」：通过 USB 数据线或局域网从电脑助手同步来的壁纸，独立于内置库；
- 「我的图片」：可导入你自己的图片作为壁纸；
- 支持查看大图、保存到系统相册（方便在「设置 → 墙纸」设为壁纸）；
- 横屏/竖屏旋转后自适应重排（不锁死全屏、不固定列数，避免竖屏被裁切或看不到部分壁纸）；
- 本地运行，不联网、无广告、无统计分析、无账号系统；不使用任何第三方 SDK。

### 2）Windows 电脑助手（`电脑助手\`）

- **USB 一键更新 iPad 壁纸库**（`一键更新到iPad.bat` 或 `启动壁纸引擎助手.bat` 菜单 `[6]`）：
  1. **先读取 iPad** 的 `Documents/Synced` 壁纸库清单；
  2. **再对照电脑端** Wallpaper Engine 壁纸库（Steam 订阅目录；自动检测 Steam 库位置），**只转换 iPad 缺少的新壁纸**；
  3. 同步时**移除 iPad 上已取消订阅的旧壁纸**；
  4. 每次更新在 `电脑助手\更新记录\` 生成一份 JSON 记录，**保留最近 2 份**，更早的记录移入 `电脑助手\回收站\`；
  5. 通过 USB 直接写入 App 的 `Documents/Synced`，**不需要 WiFi、不需要重新下载安装 IPA、不修改 App 本体**；
  6. 单实例保护，带可见进度窗口；自动重启失控的 Wallpaper Engine 进程。
- **未安装 Wallpaper Engine 也可以体验**：公开体验版在检测不到 Wallpaper Engine（返回码 5）时，会自动使用随包附带的 4 张原创「电脑同步示例」壁纸（`demo-sync-001` ~ `demo-sync-004`）完成一次完整的 USB 写入演示。
- **已安装 Wallpaper Engine**：需你自行合法安装并订阅壁纸；转换脚本会尝试自动定位 Steam 库；由于公开版**不附带第三方 RePKG 解包组件**，壁纸统一按默认 16:9 居中/显著性方式裁剪渲染为 2360×1640；如需保留 Wallpaper Engine 场景壁纸作者设计比例，请自行按权利许可获取并配置兼容的解析组件（本项目不提供、不引导规避任何付费或版权保护）。
- **局域网/网页同步（可选）**：`助手.py` 菜单 `[1]` 可在同一 WiFi 下向 App 提供同步服务（不经过外网）。
- **本地隐私**：所有壁纸扫描、转换、同步全部在本机完成，不上传云端、不收集任何数据。

---

## 三、电脑要求与快速使用

| 项目 | 要求 |
| --- | --- |
| iPad | iPadOS 17 或更高（iPadOS 26 已适配）；仅限自有设备；需自行用 Apple ID 签名安装未签名 IPA |
| Windows | Windows 10 / 11 x64 |
| 侧载工具 | [Sideloadly](https://sideloadly.io/)（第三方免费工具，请从其官网下载）或你自己的合法签名方式 |
| USB 驱动 | 安装 Microsoft Store 的「Apple Devices」或 iTunes，保证电脑能识别 iPad |
| Python（仅电脑助手菜单需要） | Python 3.9+；安装时勾选 `Add python.exe to PATH`。直接双击 `工具\ipad_sync.exe` 不需要 Python |
| Wallpaper Engine（可选） | 如需同步自己的电脑壁纸，需自行从 Steam 合法购买/安装并订阅；公开体验演示无需安装 |

详细图文步骤见 **[使用说明.md](使用说明.md)**（压缩包内附 `使用说明.html` / `使用说明.txt`）。

---

## 四、仓库目录结构

```
.
├─ .github/workflows/build-ipa.yml   # GitHub Actions：macOS 云构建未签名 IPA（仅上传 artifact，不自动发布）
├─ WallpaperGallery/                 # iPad App SwiftUI 源码（v6.5.0 / build 12）
│  ├─ *.swift
│  ├─ Assets.xcassets/               # App 图标等（原创）
│  └─ Resources/Wallpapers/          # 8 张原创抽象示例壁纸 + manifest.json（CC0）
├─ 电脑助手/                         # Windows 电脑助手（脚本 + 公开版 ipad_sync.exe 在 Release 压缩包内）
│  ├─ 助手.py                        # 菜单助手（WiFi 同步 / 转换 / 一键更新 / 状态）
│  ├─ 启动壁纸引擎助手.bat
│  ├─ 一键更新到iPad.bat             # USB 一键更新入口
│  ├─ 工具/
│  │  ├─ ipad_sync.py                # USB 同步核心（PyInstaller 打包为 ipad_sync.exe）
│  │  ├─ convert_wallpapers.ps1      # PowerShell 转换脚本（自动检测 Steam 库）
│  │  └─ builtin_ids.json            # 内置示例 ID（用于过滤不重复推送）
│  └─ wallpapers/                    # 4 张原创「电脑同步示例」+ manifest.json（CC0）
├─ LICENSES/                         # 第三方许可证原文（GPL-3.0 / 7-Zip LGPL / PyInstaller）
├─ project.yml                       # XcodeGen 工程描述
├─ README.md                         # 本文件
├─ 使用说明.md                       # 详细使用说明
├─ DISCLAIMER.md                     # 免责声明与合规使用条款（中英）
├─ LICENSE                           # MIT（代码）
├─ LICENSE-WALLPAPERS.md             # CC0 1.0（原创示例壁纸）
└─ THIRD_PARTY_NOTICES.md            # 第三方组件与许可说明
```

> 本仓库**不包含**：任何第三方/成人/受版权保护壁纸、个人私有壁纸库、`repkg_cli`、用户更新记录、设备标识符、访问令牌。Release 中的 exe 仅由上述公开源码、公开脚本、原创示例图片与公开版 `ipad_sync.exe` 打包而成。

---

## 五、从源码构建

### iPad App（需要 macOS + Xcode 16+ + [XcodeGen](https://github.com/yonaskolb/XcodeGen)）

```bash
brew install xcodegen
xcodegen generate
xcodebuild -project WallpaperGallery.xcodeproj -scheme WallpaperGallery \
  -configuration Release -sdk iphoneos -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build
# 将 build/Build/Products/Release-iphoneos/WallpaperGallery.app 放入 Payload/ 后 zip 成 IPA
```

也可以直接在 GitHub Actions 页面手动运行 **Build iPad App (IPA)** 工作流，下载 `WallpaperGallery-ipa` artifact（只上传构建产物，不创建 Release、不写入仓库）。

### Windows 电脑助手

- 直接运行：需要 Python 3.9+（仅用标准库）；
- 打包 `ipad_sync.exe`：在 Windows 上 `pip install pymobiledevice3 pyinstaller` 后使用 PyInstaller 打包 `工具\ipad_sync.py`（单文件、控制台模式），即可得到 `工具\ipad_sync.exe`。

---

## 六、合规、免责与第三方声明（摘要）

- **仅供个人学习、研究与技术交流，严禁用于任何违法违规用途**；
- 严禁利用本项目制作、存储、传播任何色情低俗（含任何涉及未成年人的性化/色情内容）、暴力恐怖、赌博诈骗、侵权盗版、侵犯他人隐私肖像名誉或知识产权的内容，或从事任何违反中华人民共和国法律法规、使用者所在地法律法规、GitHub 服务条款、Apple/Valve/Steam 等第三方条款的行为；
- 与 Wallpaper Engine、RePKG、Valve、Steam、Apple、Sideloadly、Microsoft、7-Zip、PyInstaller 等均无关联或背书关系；相关商标归各自权利人所有；
- 用户自行导入、转换、同步的任何内容须确保拥有合法权利与授权；未签名 IPA 仅限在自有设备上签名、安装与测试，不得分发、转售或用于商业用途；
- 本软件按「现状」提供，不附带任何明示或默示担保；因使用或无法使用本软件造成的任何损失或法律责任由使用者自行承担；如不同意本条款请立即停止使用并删除全部副本。

完整条款请务必阅读 **[DISCLAIMER.md](DISCLAIMER.md)**；第三方组件许可见 **[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)**。

---

## 七、License

- 源代码：**MIT**（见 [LICENSE](LICENSE)）
- 原创示例壁纸（8 张内置 + 4 张电脑同步示例）：**CC0 1.0**（见 [LICENSE-WALLPAPERS.md](LICENSE-WALLPAPERS.md)）
- 第三方组件：按各自许可（见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)）

---

## English Legal Notice (Summary)

**For personal study, research and technical exchange ONLY. Any illegal or unlawful use is strictly prohibited.**

This project is an unofficial open-source learning project and is **not affiliated with, endorsed by, or sponsored by** Wallpaper Engine, RePKG, Valve, Steam, Apple, Microsoft, Sideloadly, 7-Zip, or PyInstaller. All third-party names and trademarks belong to their respective owners.

The repository and release package contain **no third-party wallpapers, adult content, or copyrighted characters/assets** — only 12 original abstract sample wallpapers generated procedurally (8 built-in + 4 PC-sync demos, CC0). You are solely responsible for ensuring that any wallpaper or image you import, convert, or sync is lawful and that you have all necessary rights and permissions.

You must NOT use this project for any purpose that violates applicable laws or regulations (including but not limited to child sexual exploitation or abuse, pornography, violence, terrorism, gambling, fraud, copyright/trademark infringement, privacy violations, or circumvention of paid services or technical protection measures). The unsigned IPA is for installing and testing on your own devices with your own Apple ID only; do not redistribute, resell, or use it commercially.

THIS SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND. THE AUTHORS AND CONTRIBUTORS SHALL NOT BE LIABLE FOR ANY CLAIM, DAMAGES, OR OTHER LIABILITY ARISING FROM THE USE OF THIS PROJECT. If you do not agree, stop using it and delete all copies immediately.

See **[DISCLAIMER.md](DISCLAIMER.md)** for the complete bilingual terms.
