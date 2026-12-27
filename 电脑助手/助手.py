#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""壁纸引擎 · 电脑助手（v12 · 公开体验版，先读 iPad、增量更新并移除已取消订阅版）

公开体验版说明：仅分发程序脚本与 4 张原创「电脑同步示例」壁纸；不含任何第三方壁纸、
不含任何解包组件（RePKG 未包含，按默认 16:9 比例渲染）；不收集或上传任何用户数据。

主要功能：
    1) 同步服务：在 8765 端口把 wallpapers/ 里「已经转换好的 iPad 尺寸壁纸」提供给 iPad 上的
       「壁纸引擎」App（旧的 WiFi 无线方式，保留备用）。
    2) 转换壁纸：调用 工具\\convert_wallpapers.ps1（Wallpaper Engine + RePKG 读设计比例 → 去时钟 → 裁剪 2360×1640 → 按订阅日期排序写清单）
    3) 放行防火墙：自动提权（弹 UAC）后放行 TCP 8765 与 UDP 52911。
    4) 查看状态：电脑名、局域网地址、已转换张数、工具是否齐全。
    5) 一键更新 iPad 壁纸库（推荐）：先通过 USB 读取 iPad「壁纸引擎」里已有的壁纸库，再对照电脑端
       Wallpaper Engine 壁纸库，只把 iPad 还没有的新订阅壁纸转换并写进「电脑同步」目录；
       同时把 iPad 上已经取消订阅/电脑端已移除的旧同步壁纸从「电脑同步」里移除（图片和缩略图一起删，
       保存到「我的图片」的不受影响）；不用同一个 WiFi、不用重新打包/重装 App。
       日常最省事的方式：直接双击桌面上的「一键更新到iPad」快捷方式（或文件夹里的
       「一键更新到iPad.bat」），会弹出一个可见的进度窗口，实时显示进度；Wallpaper Engine
       已有实例不响应时会自动重启后再继续。
       每次更新都会在「更新记录」文件夹生成一份记录（供下次更新对照）；每次只保留最近 2 份，
       更早的那份在再下一次更新完成后自动移入 Windows 回收站。
       同时会把结果写到 工具\\最近同步.txt 方便回看。
       只有第一次从 v6.4 升级到 v6.5 需要装一次新的 WallpaperGallery.ipa 来开启 USB 文件共享；
       以后加新壁纸都不需要再动 App。

用法：
    双击「启动壁纸引擎助手.bat」→ 菜单里输入数字回车。
    也可以命令行直接调用（bat 会转发参数）：
        助手.py serve            开始 WiFi 同步（等同菜单 1）
        助手.py convert [...]    增量转换（等同菜单 2）
        助手.py full [...]       全部重转 -Force（等同菜单 3）
        助手.py firewall         放行防火墙（等同菜单 4）
        助手.py status           查看状态（等同菜单 5）
        助手.py update           一键更新到 iPad（USB，等同菜单 6）
        助手.py update --dry-run 只检测 iPad 和统计，不写入
"""
from __future__ import annotations

import base64
import concurrent.futures
import ctypes
import hashlib
import json
import os
import re
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time
import urllib.error
import urllib.request
import uuid
import zipfile
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer

PORT = int(os.environ.get("WEIPAD_PORT", "8765") or "8765")
DISCOVERY_PORT = int(os.environ.get("WEIPAD_DISCOVERY_PORT", "52911") or "52911")

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(BASE_DIR, "wallpapers")
TOOLS_DIR = os.path.join(BASE_DIR, "工具")
CONVERT_PS1 = os.path.join(TOOLS_DIR, "convert_wallpapers.ps1")
REPKG_DIR = os.path.join(TOOLS_DIR, "repkg_cli")
MANIFEST = os.path.join(ROOT, "manifest.json")

IS_WIN = os.name == "nt"
WE_DEFAULT = os.environ.get("WEIPAD_WE_DIR", r"C:\Program Files (x86)\Steam\steamapps\common\wallpaper_engine")
FW_RULE_TCP = "壁纸引擎电脑助手"
FW_RULE_UDP = "壁纸引擎电脑助手-UDP"

try:  # 老终端里个别字符打印不出来时不要崩
    sys.stdout.reconfigure(errors="replace")
    sys.stderr.reconfigure(errors="replace")
except Exception:
    pass


# ----------------------------------------------------------------------------
# 基础信息
# ----------------------------------------------------------------------------

def item_count() -> int:
    try:
        with open(MANIFEST, "r", encoding="utf-8") as f:
            data = json.load(f)
        return len(data) if isinstance(data, list) else 0
    except Exception:
        return 0


def pc_name() -> str:
    try:
        return socket.gethostname() or "电脑"
    except Exception:
        return "电脑"


def lan_ips() -> list:
    ips = []
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.connect(("8.8.8.8", 80))
        ip = s.getsockname()[0]
        s.close()
        if ip and not ip.startswith("127."):
            ips.append(ip)
    except Exception:
        pass
    try:
        for info in socket.getaddrinfo(socket.gethostname(), None, socket.AF_INET):
            ip = info[4][0]
            if ip and not ip.startswith("127.") and ip not in ips:
                ips.append(ip)
    except Exception:
        pass
    return ips


def port_in_use(port: int = PORT) -> bool:
    s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    s.settimeout(0.4)
    try:
        return s.connect_ex(("127.0.0.1", port)) == 0
    finally:
        s.close()


# ----------------------------------------------------------------------------
# 1) 同步服务（HTTP + UDP 发现）
# ----------------------------------------------------------------------------

class Handler(SimpleHTTPRequestHandler):
    def log_message(self, fmt, *args):  # 安静一点，不刷屏
        pass

    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        try:
            super().end_headers()
        except (BrokenPipeError, ConnectionResetError):
            pass

    def do_GET(self):
        path = self.path.split("?")[0]
        if path == "/api/ping":
            body = json.dumps(
                {"app": "weipad", "name": pc_name(), "port": PORT, "count": item_count()},
                ensure_ascii=False,
            ).encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        if path == "/api/list":
            try:
                with open(MANIFEST, "rb") as f:
                    body = f.read()
            except OSError:
                self.send_error(404, "manifest not found")
                return
            self.send_response(200)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        try:
            super().do_GET()
        except (BrokenPipeError, ConnectionResetError):
            pass


def udp_responder(stop: threading.Event) -> None:
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    try:
        s.bind(("0.0.0.0", DISCOVERY_PORT))
    except OSError as e:
        print("  [警告] UDP 发现端口 %d 绑定失败：%s（可在 iPad 手动输入电脑地址）" % (DISCOVERY_PORT, e))
        return
    s.settimeout(1.0)
    while not stop.is_set():
        try:
            data, addr = s.recvfrom(1024)
        except socket.timeout:
            continue
        except OSError:
            break
        if data.strip() == b"WEIPAD_DISCOVER":
            info = {"app": "weipad", "name": pc_name(), "port": PORT, "count": item_count()}
            try:
                s.sendto(json.dumps(info, ensure_ascii=False).encode("utf-8"), addr)
            except OSError:
                pass
    s.close()


def cmd_serve() -> int:
    if not os.path.isfile(MANIFEST):
        print("找不到 wallpapers\\manifest.json。")
        print("请确认「壁纸引擎电脑助手」文件夹是完整的（里面有 wallpapers 文件夹和 工具 文件夹）。")
        return 1

    stop = threading.Event()
    threading.Thread(target=udp_responder, args=(stop,), daemon=True).start()

    handler = partial(Handler, directory=ROOT)
    try:
        httpd = ThreadingHTTPServer(("0.0.0.0", PORT), handler)
    except OSError as e:
        stop.set()
        print("端口 %d 被占用，无法启动：%s" % (PORT, e))
        print("可能电脑助手已经开了一个窗口，直接用那个就行。")
        return 1

    print("=" * 62)
    print("  壁纸引擎 · 电脑助手  已启动（同步中）")
    print("  可同步壁纸：%d 张（全部 2360×1640，已适配 iPad 10）" % item_count())
    ips = lan_ips()
    if ips:
        print("  电脑地址（自动查找失败时在 iPad 里手动输入）：")
        for ip in ips:
            print("      %s:%d" % (ip, PORT))
    else:
        print("  [提示] 电脑好像没联网：请先把电脑和 iPad 连到同一个 WiFi / 手机热点。")
    print()
    print("  下一步：打开 iPad 上的「壁纸引擎」→ 点「连接电脑」→ 自动扫描并同步。")
    print("  如果 iPad 一直找不到：在本窗口按 Ctrl+C 回到菜单，按 4 放行防火墙后再试。")
    print("  同步完成后，按 Ctrl+C 回到菜单，或直接关掉本窗口。")
    print("=" * 62, flush=True)

    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        stop.set()
        httpd.server_close()
    print("\n已停止同步。")
    return 0


# ----------------------------------------------------------------------------
# 2) 转换壁纸
# ----------------------------------------------------------------------------

def cmd_convert(extra=None, for_update: bool = False) -> int:
    extra = list(extra or [])
    if not os.path.isfile(CONVERT_PS1):
        print("找不到转换脚本：%s" % CONVERT_PS1)
        print("请确认「工具」文件夹没有被删掉。")
        return 1
    # 公开体验版：Wallpaper Engine 的路径由 convert_wallpapers.ps1 自动检测（Steam 注册表 / libraryfolders.vdf）。
    # 如果电脑上没有安装 Wallpaper Engine，脚本会给出提示；仅 USB 一键更新按钮支持使用随包 4 张原创示例壁纸。
    cmd = ["powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", CONVERT_PS1] + extra
    print("开始转换（窗口里会逐张显示进度，中途别关窗口）…", flush=True)
    t0 = time.time()
    try:
        rc = subprocess.call(cmd, cwd=TOOLS_DIR)
    except FileNotFoundError:
        print("找不到 powershell.exe，无法转换。")
        return 1
    except KeyboardInterrupt:
        print("\n已中断转换。")
        return 130
    mins, secs = divmod(int(time.time() - t0), 60)
    print("用时 %d 分 %d 秒。" % (mins, secs))
    if rc == 0:
        print("转换完成！现在一共有 %d 张可同步壁纸。" % item_count())
        if not for_update:
            print("接着：菜单里按 1 开始同步，再到 iPad 上点「连接电脑」即可。")
        return 0
    print("转换脚本异常结束（返回码 %d），请往上翻看红色报错。" % rc)
    return rc or 1


# ----------------------------------------------------------------------------
# 3) 防火墙放行
# ----------------------------------------------------------------------------

def is_admin() -> bool:
    if not IS_WIN:
        return False
    try:
        return bool(ctypes.windll.shell32.IsUserAnAdmin())
    except Exception:
        return False


def rule_exists(name: str) -> bool:
    if not IS_WIN:
        return False
    try:
        r = subprocess.run(
            ["netsh", "advfirewall", "firewall", "show", "rule", "name=" + name],
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        )
        return r.returncode == 0
    except Exception:
        return False


def relaunch_elevated(args) -> bool:
    """用 UAC 管理员身份重新打开自己（会弹「用户账户控制」窗口）。"""
    if not IS_WIN:
        return False
    try:
        params = '"%s" %s' % (os.path.abspath(__file__), " ".join(args))
        rc = ctypes.windll.shell32.ShellExecuteW(None, "runas", sys.executable, params, BASE_DIR, 1)
        return int(rc) > 32
    except Exception:
        return False


def _netsh(*args) -> int:
    try:
        return subprocess.call(["netsh", "advfirewall", "firewall"] + list(args),
                               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except Exception:
        return 1


def cmd_firewall(elevated: bool = False) -> int:
    if not IS_WIN:
        print("防火墙放行只对 Windows 有意义；当前系统直接就能被局域网访问。")
        return 0
    if not is_admin():
        print("放行防火墙需要管理员权限，马上弹出「用户账户控制」窗口，请点「是」…")
        if relaunch_elevated(["firewall", "--elevated"]):
            print("已在新窗口里继续放行，完成后会自动提示。本窗口不用管。")
            return 0
        print("没有拿到管理员权限（点了「否」或系统拦截）。可以右键「启动壁纸引擎助手.bat」→ 以管理员身份运行，再按 4。")
        return 1

    for name in (FW_RULE_TCP, FW_RULE_UDP):
        _netsh("delete", "rule", "name=" + name)
    _netsh("add", "rule", "name=" + FW_RULE_TCP, "dir=in", "action=allow",
           "protocol=TCP", "localport=%d" % PORT)
    _netsh("add", "rule", "name=" + FW_RULE_UDP, "dir=in", "action=allow",
           "protocol=UDP", "localport=%d" % DISCOVERY_PORT)

    ok_tcp = rule_exists(FW_RULE_TCP)
    ok_udp = rule_exists(FW_RULE_UDP)
    print("防火墙放行结果：")
    print("  TCP %d（同步图片）：%s" % (PORT, "已放行" if ok_tcp else "失败"))
    print("  UDP %d（自动发现）：%s" % (DISCOVERY_PORT, "已放行" if ok_udp else "失败"))
    if elevated:
        try:
            input("\n按回车键关闭本窗口…")
        except Exception:
            pass
    return 0 if (ok_tcp and ok_udp) else 1


# ----------------------------------------------------------------------------
# 4) 状态
# ----------------------------------------------------------------------------

def cmd_status() -> int:
    print("电脑名称：%s" % pc_name())
    print("已转换壁纸：%d 张   （%s）" % (item_count(), "存在" if os.path.isfile(MANIFEST) else "缺少 manifest.json"))
    rec_dir = os.path.join(BASE_DIR, "更新记录")
    recs = []
    if os.path.isdir(rec_dir):
        recs = sorted(f for f in os.listdir(rec_dir) if f.startswith("更新_") and f.lower().endswith(".json"))
    if recs:
        latest_txt = recs[-1]
        try:
            with open(os.path.join(rec_dir, recs[-1]), "r", encoding="utf-8") as rf:
                rj = json.load(rf)
            latest_txt = "%s（%s，本次补进 %s 张，移除 %s 张，失败 %d 张）" % (
                recs[-1], rj.get("status", "?"), rj.get("synced_new_count", 0),
                rj.get("removed_from_ipad_count", 0), len(rj.get("converted_failed") or []))
        except Exception:
            pass
        print("更新记录：%d 份（保留最近 2 份，更早的移入回收站）；最新：%s" % (len(recs), latest_txt))
    else:
        print("更新记录：暂无")
    ips = lan_ips()
    if ips:
        for ip in ips:
            print("局域网地址：%s:%d" % (ip, PORT))
    else:
        print("局域网地址：没联网 / 没连 WiFi")
    print("同步端口 %d：%s" % (PORT, "已有电脑助手在运行" if port_in_use() else "空闲（还没启动同步）"))
    print("转换脚本：%s" % ("OK" if os.path.isfile(CONVERT_PS1) else "缺少 工具\\convert_wallpapers.ps1"))
    print("RePKG 组件：未包含（公开体验版不附带第三方解包组件，按默认 16:9 比例渲染）")
    print("Wallpaper Engine：由转换脚本自动检测（需自行安装并合法订阅壁纸；未安装时 USB 一键更新会使用随包 4 张原创示例）")
    dotnet = shutil.which("dotnet") or (r"C:\Program Files\dotnet\dotnet.exe"
                                        if os.path.isfile(r"C:\Program Files\dotnet\dotnet.exe") else None)
    print(".NET 运行时：%s" % ("OK" if dotnet else "没找到（转换会退回 16:9 比例渲染）"))
    if IS_WIN:
        print("防火墙规则：TCP %s / UDP %s" % (
            "已放行" if rule_exists(FW_RULE_TCP) else "未放行（菜单按 4）",
            "已放行" if rule_exists(FW_RULE_UDP) else "未放行（菜单按 4）",
        ))
    return 0


# ----------------------------------------------------------------------------
# 5) 一键更新 iPad 壁纸库（USB 数据线，可见进度窗口；不重装 App、带单实例保护）
# ----------------------------------------------------------------------------

SYNC_EXE = os.path.join(TOOLS_DIR, "ipad_sync.exe")
SYNC_LOG = os.path.join(TOOLS_DIR, "最近同步.txt")


def cmd_update_library(dry_run: bool = False) -> int:
    """调用 工具\\ipad_sync.exe：先读取 iPad 壁纸库 → 对照电脑端 Wallpaper Engine 壁纸库 →
    只转换 iPad 缺少的新壁纸 → 通过 USB 写进 iPad 的 Documents/Synced，并移除已取消订阅的旧壁纸；同时生成更新记录。
    不需要 WiFi、不需要重新打包 / 重装 App；实时显示转换与同步进度。
    """
    sync_py = os.path.join(TOOLS_DIR, "ipad_sync.py")
    if os.path.isfile(SYNC_EXE):
        args = [SYNC_EXE, "--apply"] + (["--dry-run"] if dry_run else [])
    elif os.path.isfile(sync_py):
        args = [sys.executable, sync_py, "--apply"] + (["--dry-run"] if dry_run else [])
    else:
        print("找不到 USB 同步程序：%s" % SYNC_EXE)
        print("请确认「工具」文件夹里的 ipad_sync.exe 还在（重新解压完整的发布包可恢复）。")
        return 1
    print("开始一键更新（先读 iPad 再对照电脑，只转缺少的新壁纸并移除已取消订阅的；中途别拔线，请不要重复点击）…", flush=True)
    try:
        rc = subprocess.call(args, cwd=BASE_DIR)
    except Exception as e:
        print("启动 USB 同步程序失败：%s" % e)
        return 1
    if rc == 0:
        print("完成。切回 iPad 上的「壁纸引擎」：从后台切回来会自动刷新；如果一直开在前台，点一下刷新按钮或下拉列表。")
    elif rc == 4:
        print("部分完成：有少数新壁纸这次没转换成功，已记在最新更新记录里；下次双击会自动重试（已成功的不会重跑）。")
    elif rc == 3:
        print("需要最后装一次新版 App（v6.5）来开启 USB 文件共享；装好这一次之后，以后更新壁纸就不用再重装 App。")
    else:
        print("未完成：请看上面提示（常见原因是没插数据线 / iPad 锁屏 / 数据线松动）。")
    return rc

MENU = """
==============================================================
 壁纸引擎 · 电脑助手    已转换壁纸：{count} 张
==============================================================
  [1] 开始同步（等待 iPad 连接）        ← 平时用这个
  [2] 转换新订阅的壁纸（只转新增的，每张约 3~5 秒）
  [3] 全部重新转换（当前 {count} 张，约 10 分钟）
  [4] 放行防火墙（自动弹管理员确认）
  [5] 查看状态（地址 / 张数 / 工具 / 更新记录）
  [6] 一键更新 iPad 壁纸库（先读 iPad 再对照电脑，只转缺少的、移除已取消订阅的） ★
  [0] 退出
--------------------------------------------------------------
  说明：[6] 每次生成 1 份更新记录（保留最近 2 份，更早的移入回收站）"""


def menu() -> int:
    while True:
        print(MENU.format(count=item_count()))
        try:
            choice = input(" 输入数字后按回车（直接回车 = 1）：").strip()
        except (EOFError, KeyboardInterrupt):
            print()
            return 0
        if choice in ("", "1"):
            cmd_serve()
        elif choice == "2":
            cmd_convert([])
        elif choice == "3":
            try:
                confirm = input(" 确认全部重新渲染？约 15 分钟，输入 y 回车继续：").strip().lower()
            except (EOFError, KeyboardInterrupt):
                confirm = ""
            if confirm == "y":
                cmd_convert(["-Force"])
            else:
                print(" 已取消。")
        elif choice == "4":
            cmd_firewall()
        elif choice == "5":
            cmd_status()
            try:
                input("\n 按回车键返回菜单…")
            except (EOFError, KeyboardInterrupt):
                print()
        elif choice == "6":
            try:
                cmd_update_library()
            except KeyboardInterrupt:
                print("\n 已中断。")
            except Exception as e:
                print("\n [错误] %s: %s" % (type(e).__name__, e))
            try:
                input("\n 按回车键返回菜单…")
            except (EOFError, KeyboardInterrupt):
                print()
        elif choice == "0":
            return 0
        else:
            print(" 没有这个选项，请输入 0~6。")
            time.sleep(0.6)


def main(argv) -> int:
    args = list(argv[1:])
    if not args:
        return menu()
    cmd = args[0].lower()
    rest = args[1:]
    if cmd in ("serve", "1"):
        return cmd_serve()
    if cmd in ("convert", "2"):
        return cmd_convert(rest)
    if cmd in ("full", "3"):
        return cmd_convert(["-Force"] + rest)
    if cmd in ("firewall", "4"):
        return cmd_firewall("--elevated" in rest)
    if cmd in ("status", "5"):
        return cmd_status()
    if cmd in ("update", "6"):
        try:
            return cmd_update_library(dry_run="--dry-run" in rest)
        except KeyboardInterrupt:
            print("\n已中断。")
            return 130
        except Exception as e:
            print("[错误] %s: %s" % (type(e).__name__, e))
            return 1
    if cmd in ("-h", "--help", "help"):
        print(__doc__)
        return 0
    print("不认识的命令：%s（可用：serve / convert / full / firewall / status / update）" % args[0])
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))