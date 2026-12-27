# 第三方组件与许可说明 / Third-Party Notices

本项目公开仓库与公开 Release 发布包仅按以下方式使用开源/第三方组件；各组件版权与许可归其各自权利人所有。本项目与这些组件及其维护者、关联公司**无任何隶属、合作、赞助或背书关系**。

| 组件 | 用途 | 许可 | 说明 / 链接 |
| --- | --- | --- | --- |
| **pymobiledevice3** | Windows 电脑助手通过 USB（Apple 文件共享 / House Arrest）与 iPad 通信 | GPL-3.0 | 许可全文见 `LICENSES/GPL-3.0.txt`；源码：https://github.com/doronz88/pymobiledevice3 。公开版 `工具\ipad_sync.exe` 为该脚本及 pymobiledevice3 的 PyInstaller 打包产物，按 GPL-3.0 分发；如需对应源码可从本仓库 `电脑助手\工具\ipad_sync.py` 及上游仓库获取。 |
| **PyInstaller** | 将 `ipad_sync.py` 打包为单文件 Windows 控制台程序 | GPL-2.0（含引导程序例外） | 许可与例外见 `LICENSES/PyInstaller-COPYING.txt`；https://pyinstaller.org/ 。 |
| **7-Zip** | 制作 Windows 自解压 exe 的 SFX 模块 | LGPL | 许可见 `LICENSES/7-Zip-LGPL.txt`；https://www.7-zip.org/ 。自解压包中使用的 `7z.sfx` / `7z.dll` 版权归 Igor Pavlov 所有。 |
| **XcodeGen / GitHub Actions** | 云端生成 Xcode 工程、构建未签名 IPA | 各自开源/服务条款 | 仅用于构建流程；https://github.com/yonaskolb/XcodeGen 、https://docs.github.com/ 。 |
| **Apple SDK / SwiftUI** | iPad App 界面与系统能力 | Apple SDK 条款 | 源码使用 Apple 公开 API；未分发 Apple SDK 文件。 |

**不包含的组件**：公开仓库与公开 Release **不包含** RePKG / `repkg_cli`、Wallpaper Engine、Steam 客户端或任何第三方壁纸/角色/受版权保护的图片。Wallpaper Engine 与 Steam 创意工坊内容的版权归 Valve 及相应权利人所有，本项目不提供任何破解或规避付费/订阅/版权保护的功能。

**无担保声明**：上述第三方组件按各自许可「现状」提供，不附带任何明示或默示担保；适用法律允许的最大范围内，其作者与贡献者不对使用造成的损失负责。详见 `DISCLAIMER.md`。

## English Summary

- **pymobiledevice3**: GPL-3.0 (see `LICENSES/GPL-3.0.txt`). Bundled inside the public `ipad_sync.exe`; corresponding source available in `电脑助手/工具/ipad_sync.py` and upstream.
- **PyInstaller**: GPL-2.0 with bootloader exception (see `LICENSES/PyInstaller-COPYING.txt`).
- **7-Zip SFX**: LGPL (see `LICENSES/7-Zip-LGPL.txt`).
- **Not included**: RePKG/`repkg_cli`, Wallpaper Engine, Steam, or any third-party wallpapers/copyrighted characters.
- All third-party names and trademarks belong to their respective owners; no affiliation or endorsement is implied.
