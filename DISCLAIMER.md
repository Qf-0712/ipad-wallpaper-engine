# 免责声明与合规使用条款 / Disclaimer & Acceptable Use Terms

> 最后更新：2026-12-27
>
> **请在使用、下载、解压、复制、修改或分发本项目（包括源代码、文档、示例素材、编译产物、自解压 exe 与 Windows 电脑助手，以下统称“本项目”）之前，完整阅读本文件。任何使用行为均视为你已阅读、理解并同意本文件全部条款。如不同意，请立即停止使用并删除全部副本。**

---

## 一、中文条款

### 1. 项目性质与目的

本项目是一个开源的**个人学习、研究与技术交流**项目，用于演示 iPad 原生 SwiftUI 静态壁纸客户端、Windows 本地 USB 文件同步与壁纸渲染转换的技术实现。本项目不提供、不鼓励、不纵容任何违法违规内容或行为。

### 2. 严禁用于违法违规用途

你承诺**不得**利用本项目（包括其源代码、衍生作品、编译产物、示例素材、电脑助手、同步功能及任何相关服务）从事任何违反中华人民共和国法律法规、香港特别行政区/澳门特别行政区/台湾地区有关规定以及你所在地/使用地任何适用法律法规、监管规定、公序良俗或第三方平台规则的行为，包括但不限于：

1. 制作、复制、发布、存储、传播、交易或协助传播**色情、淫秽、低俗内容**，或**任何涉及未成年人的性化、色情、性剥削、性虐待内容**（无论虚构或现实）；
2. 制作、传播或宣扬**暴力、恐怖主义、极端主义、自残、自杀**或以危险方式危害人身安全的内容；
3. 从事**赌博、诈骗、洗钱、非法集资、传销、虚假广告**或其他财产违法犯罪活动；
4. **侵犯著作权、商标权、专利权、商业秘密、肖像权、隐私权、名誉权、个人信息权益**或其他合法权益（包括盗版、破解、绕过付费墙或技术保护措施、搬运受版权保护的作品等）；
5. **人肉搜索、网络暴力、骚扰、跟踪、威胁、仇恨言论、歧视**，或泄露他人隐私、个人身份信息、住址、联系方式等；
6. 制作、传播**计算机病毒、木马、勒索软件、恶意代码**，或实施网络攻击、非法侵入、干扰计算机信息系统、绕过安全认证等行为；
7. 冒用本项目作者、贡献者或任何第三方名义进行招摇撞骗、虚假背书、欺诈或误导；
8. 其他违反法律法规、行政法规、地方性法规、部门规章、公序良俗或 GitHub 服务条款、Apple 开发者/终端用户条款、Steam/Valve 条款的行为。

### 3. 壁纸内容、知识产权与第三方权利

1. 本公开仓库与公开 Release 发布包**不包含**任何第三方壁纸、成人内容、游戏/动漫角色素材、商业素材或来源不明的图片；公开版仅包含 **12 张由程序算法从零生成的原创抽象示例壁纸**（8 张内置 `sample-001`~`sample-008`、4 张电脑同步示例 `demo-sync-001`~`demo-sync-004`，以 CC0 1.0 公有领域贡献方式提供，详见 `LICENSE-WALLPAPERS.md`）。
2. 若你自行导入、转换、同步或分发任何壁纸、图片、场景文件或其他内容，你须**自行确认并确保拥有合法权利与完整授权**（例如你是著作权人、已获得权利人明确许可、内容属于公有领域或适用法律允许的合理使用），并遵守相应许可条款；不得利用本项目侵犯他人知识产权、肖像权、隐私权或其他权益，不得规避 Wallpaper Engine / Steam 等付费、订阅或版权保护机制。
3. 因你导入、转换、同步、发布或传播的内容引发的任何投诉、索赔、行政处罚或法律责任，均由你自行承担，与本项目作者及贡献者无关。

### 4. 非官方声明

本项目为独立开源项目，与 **Wallpaper Engine、RePKG、Valve Corporation、Steam、Apple Inc.、Sideloadly、Microsoft Corporation、7-Zip、PyInstaller** 及其他第三方均**无任何隶属、合作、赞助、授权或背书关系**。相关产品名称、商标、标识归各自权利人所有，仅用于说明兼容性或技术用途。

### 5. 未成年人保护

未成年人应在监护人指导下使用本项目，不得接触或传播违法、淫秽、暴力或其他不良信息。**任何涉及未成年人的色情、性化、性剥削或性虐待内容均为绝对禁止的严重违法行为**，本项目对此零容忍；如发现此类滥用，请立即向平台及主管机关举报。

### 6. 第三方组件与许可

本项目可能使用或链接第三方开源组件，其许可条款独立适用：

- **pymobiledevice3**：GPL-3.0（详见 `LICENSES/GPL-3.0.txt`），用于 USB 设备通信；公开版 `ipad_sync.exe` 以 PyInstaller 打包时包含该组件；
- **PyInstaller**：其引导程序适用 GPL-2.0 及例外条款（详见 `LICENSES/PyInstaller-COPYING.txt`）；
- **7-Zip**：本发布使用的 7-Zip 自解压模块适用 LGPL（详见 `LICENSES/7-Zip-LGPL.txt`）；
- **GitHub Actions / actions/checkout / actions/upload-artifact** 等仅用于构建，遵循其各自条款；
- 本项目公开版**不包含** RePKG / `repkg_cli` 及相关二进制/DLL；Wallpaper Engine 及其工坊内容归 Valve 及相关权利人所有。

上述组件仅按各自许可使用，不构成本项目对其的背书。完整说明见 `THIRD_PARTY_NOTICES.md`。

### 7. 隐私与本地处理

本项目设计为本地运行：Wallpaper Engine 壁纸扫描、转换、USB/局域网同步均在用户自己的电脑与 iPad 本地完成，不上传云端、不收集、不存储、不分享任何用户数据，不含广告或统计分析 SDK。你应自行妥善保管本地文件、设备与账号，避免将含个人隐私、敏感信息或违法内容的数据同步到共享设备或公开传播。

### 8. 无担保与责任限制

本项目按「**现状**」及「**现有**」提供，不附带任何明示或默示的担保，包括但不限于适销性、特定用途适用性、不侵权、无错误、不中断、安全或无病毒。在适用法律允许的最大范围内，项目作者、贡献者、维护者不对因使用或无法使用本项目而产生的任何直接、间接、 incidental、特殊、惩罚性或后果性损失（包括数据丢失、设备损坏、账号封禁、第三方索赔、行政处罚等）承担任何责任。你使用本项目即表示自行承担全部风险。

### 9. 未签名 IPA 与设备限制

公开版 `WallpaperGallery.ipa` 为**未签名**安装包，需你自备 Apple ID 或开发者证书自行签名，且仅限安装在**你自有或已获合法授权**的设备上进行个人测试与学习；免费 Apple ID 签名 7 天过期后需重新签名。你不得将签好名的 IPA 或应用分发给他人、转售、出租、商业使用，或用于任何规避 Apple 开发者协议或付费机制的行为。

### 10. 合规、举报与条款变更

如发现任何单位或个人利用本项目从事违法违规活动，请保留证据并向 GitHub、相关网络平台或主管机关举报；本项目作者及贡献者可依法配合调查，并有权在不事先通知的情况下移除违规内容、限制或终止相关服务。本条款可能随法律法规与项目更新而修订，修订后继续使用视为接受更新后的条款。

### 11. 接受条款

**下载、解压、运行、复制、修改、分发或以其他任何方式使用本项目，即表示你已完整阅读并同意本免责声明全部内容。如不同意任何条款，请立即停止使用并删除本项目全部副本。**

---

## English Legal Notice

**READ CAREFULLY BEFORE DOWNLOADING, EXTRACTING, COPYING, MODIFYING, DISTRIBUTING, OR USING THIS PROJECT (INCLUDING SOURCE CODE, DOCUMENTATION, SAMPLE ASSETS, COMPILED ARTIFACTS, THE SELF-EXTRACTING EXE AND THE WINDOWS HELPER, COLLECTIVELY "THE PROJECT"). BY USING THE PROJECT YOU AGREE TO BE BOUND BY THESE TERMS. IF YOU DO NOT AGREE, STOP USING IT AND DELETE ALL COPIES IMMEDIATELY.**

1. **Nature and Purpose.** This is an unofficial open-source project for **personal study, research, and technical exchange only** (demonstrating an iPad SwiftUI wallpaper client, local USB file synchronization, and wallpaper rendering). It does not provide, promote, or tolerate any illegal or harmful content or activity.

2. **Prohibited Uses.** You MUST NOT use the Project for any purpose that violates any applicable law, regulation, public order, or third-party terms (including but not limited to the laws of the People's Republic of China and your local jurisdiction, GitHub Terms of Service, Apple Developer/End User terms, or Valve/Steam terms), including: (a) pornography, obscenity, or **any sexualization, exploitation, or abuse of minors**; (b) violence, terrorism, extremism, self-harm, or suicide; (c) gambling, fraud, money laundering, illegal fundraising, or deceptive practices; (d) infringement of copyright, trademark, patent, trade secret, portrait, privacy, reputation, personal information, or other rights, or circumvention of paywalls/DRM/technical protection measures; (e) doxxing, cyberbullying, harassment, stalking, threats, hate speech, or discrimination; (f) malware, viruses, hacking, unauthorized access, or interference with computer systems; or (g) impersonation, false endorsement, or any other unlawful act.

3. **Content and Intellectual Property.** The public repository and public Release package contain **no third-party wallpapers, adult content, copyrighted characters, commercial assets, or unknown-source images** — only **12 procedurally generated original abstract sample wallpapers** (8 built-in `sample-001`–`sample-008` and 4 PC-sync demos `demo-sync-001`–`demo-sync-004`, released under CC0 1.0). You are solely responsible for ensuring that any wallpaper, image, or content you import, convert, synchronize, or distribute is lawful and that you hold all necessary rights, licenses, and permissions. You bear full responsibility for any claims or liabilities arising from your content and actions.

4. **No Affiliation.** This is an independent project and is **not affiliated with, authorized by, sponsored by, or endorsed by** Wallpaper Engine, RePKG, Valve Corporation, Steam, Apple Inc., Sideloadly, Microsoft Corporation, 7-Zip, PyInstaller, or any other third party. All third-party names and trademarks belong to their respective owners and are used only for compatibility or technical reference.

5. **Protection of Minors.** Minors must use the Project only under the supervision of a guardian. **Any sexual content involving minors is strictly prohibited and is a serious crime.** The Project has zero tolerance for such abuse.

6. **Third-Party Components.** The Project may use or bundle third-party open-source components under their own licenses, including **pymobiledevice3 (GPL-3.0)**, **PyInstaller (GPL-2.0 with bootloader exception)**, and **7-Zip SFX (LGPL)**. See `THIRD_PARTY_NOTICES.md` and `LICENSES/`. The public edition does **not** include RePKG/`repkg_cli`. Wallpaper Engine and Workshop content belong to Valve and their respective rights holders.

7. **Privacy.** The Project is designed to run locally; wallpaper scanning, conversion, and USB/LAN synchronization happen on your own computer and iPad. It does not upload to the cloud or collect, store, or share personal data, and contains no advertising or analytics SDK. You are responsible for safeguarding your devices, accounts, and local files.

8. **No Warranty; Limitation of Liability.** THE PROJECT IS PROVIDED "AS IS" AND "AS AVAILABLE", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE, NON-INFRINGEMENT, ACCURACY, QUIET ENJOYMENT, OR UNINTERRUPTED, ERROR-FREE, SECURE, OR VIRUS-FREE OPERATION. TO THE MAXIMUM EXTENT PERMITTED BY LAW, THE AUTHORS AND CONTRIBUTORS SHALL NOT BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, PUNITIVE, OR CONSEQUENTIAL DAMAGES (INCLUDING DATA LOSS, DEVICE DAMAGE, ACCOUNT BANS, THIRD-PARTY CLAIMS, OR REGULATORY PENALTIES) ARISING FROM THE USE OF OR INABILITY TO USE THE PROJECT. YOU USE IT AT YOUR OWN RISK.

9. **Unsigned IPA.** The IPA is **unsigned** and must be signed by you with your own Apple ID or certificate for installation on **your own or lawfully authorized devices** for personal testing and study only. Free Apple ID signatures expire after 7 days and must be re-signed. You may not redistribute, resell, rent, or commercially use a signed IPA/app, or use it to circumvent Apple's developer terms or payment mechanisms.

10. **Enforcement and Changes.** If you become aware of any illegal misuse, please report it to GitHub, the relevant platform, or the competent authorities. The authors may remove violating content or restrict access without prior notice and may cooperate with lawful investigations. These terms may be updated; continued use constitutes acceptance of the revised terms.

**BY DOWNLOADING, EXTRACTING, RUNNING, COPYING, MODIFYING, DISTRIBUTING, OR OTHERWISE USING THE PROJECT, YOU ACKNOWLEDGE THAT YOU HAVE READ, UNDERSTOOD, AND AGREED TO THIS DISCLAIMER IN FULL. IF YOU DO NOT AGREE, STOP USING THE PROJECT AND DELETE ALL COPIES IMMEDIATELY.**
