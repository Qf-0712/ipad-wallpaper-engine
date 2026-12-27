# -*- coding: utf-8 -*-
"""把电脑上新下载的 Wallpaper Engine 壁纸，通过 USB 数据线一键写进 iPad 的「壁纸引擎」App（v12 · 公开体验版）。

公开体验版说明：
  - 本文件随公开版发布，不包含任何第三方壁纸；
  - 若电脑未安装 Wallpaper Engine，扫描电脑壁纸库时会自动退回使用随包附带的 4 张原创
    「电脑同步示例」壁纸（demo-sync-001 ~ 004），方便体验 USB 写入流程；
  - 若检测到 Wallpaper Engine 且用户已合法订阅自己的壁纸，则只转换和同步用户自己电脑上的壁纸；
    用户须自行确保对所有导入/转换/同步的内容拥有合法权利，不得用于任何违法违规用途。

工作流程（全程在可见的控制台窗口里显示进度）：
  1) 先通过 USB 读取 iPad「壁纸引擎」里已有的壁纸库（内置 + 电脑同步，并核对图片文件是否齐全）；
  2) 扫描电脑端 Wallpaper Engine 壁纸库，和 iPad 对比：找出 iPad 缺少的新壁纸，以及
     iPad 上已经取消订阅 / 电脑端已移除的电脑同步壁纸；
  3) 只转换 iPad 缺少、且本地还没转换好的那几张新壁纸（已有壁纸不重跑，不弹无关窗口）；
  4) 通过 USB 只写入新增/改动的图片和清单，并从 iPad 移除已取消订阅的电脑同步壁纸
     （同时删除 Synced 与 thumbs 里的旧文件；不改 App、不重装 IPA）；保存到「我的图片」的不受影响；
  5) 每次更新写一份记录到「更新记录」文件夹，供下一次更新对照；再下一次更新完成后，
     更早的记录移入 Windows 回收站（保留最近 2 份）。

设计要点：
  - 有单实例保护：重复双击「一键更新到 iPad」不会启动第二个转换进程，避免多个进程
    同时操作 WEShot / closeWallpaper 把 Wallpaper Engine 搞崩；
  - 电脑端 Wallpaper Engine 已有实例无法响应时，转换脚本会自动重启它后再继续；
  - 转换和同步的进度都会实时打印在当前窗口，结束后停住等回车，不会再“点了没反应”。

用法：
  ipad_sync.exe --apply                 对比 iPad / 电脑壁纸库，只转换缺失的新壁纸并推送到 iPad
  ipad_sync.exe --apply --pause         同上，结束后等待按回车（桌面快捷方式使用）
  ipad_sync.exe --apply --skip-convert  只推送已转换好的缺失壁纸（不跑转换，排查用）
  ipad_sync.exe --dry-run               只读取/对比/检测设备，不转换、不写入
"""
import argparse
import asyncio
import ctypes
import datetime as _dt
import json
import os
import re
import subprocess
import sys
import tempfile
import time
from pathlib import Path

if getattr(sys, "frozen", False):
    TOOLS_DIR = Path(sys.executable).resolve().parent
else:
    TOOLS_DIR = Path(__file__).resolve().parent
ROOT = TOOLS_DIR.parent
WALLPAPERS = ROOT / "wallpapers"
CONVERT_PS1 = TOOLS_DIR / "convert_wallpapers.ps1"
BUILTIN_IDS_JSON = TOOLS_DIR / "builtin_ids.json"
STATE_JSON = TOOLS_DIR / "usb_sync_state.json"
LOG_TXT = TOOLS_DIR / "最近同步.txt"
RECORDS_DIR = ROOT / "更新记录"

APP_BUNDLE_BASE = "com.ipadgallery.wallpaper"
MUTEX_NAME = "Local\\WeiPadUsbUpdate_v1"
_MUTEX_HANDLE = None
CREATE_NO_WINDOW = getattr(subprocess, "CREATE_NO_WINDOW", 0)


class SyncError(Exception):
    def __init__(self, code, msg):
        super().__init__(msg)
        self.code = int(code)
        self.msg = str(msg)


# ---------------------------------------------------------------- 控制台 / 单实例
def say(msg=""):
    try:
        print(msg, flush=True)
    except Exception:
        pass


class ConsoleLog(list):
    """追加日志的同时实时打印到控制台。"""

    def append(self, msg):
        super().append(str(msg))
        say(msg)


def set_console_title():
    try:
        ctypes.windll.kernel32.SetConsoleTitleW("壁纸引擎 · 一键更新到 iPad")
    except Exception:
        pass


def acquire_single_instance():
    """只允许一个 ipad_sync 实例同时运行。返回 False 表示已有一个在运行。"""
    global _MUTEX_HANDLE
    if os.name != "nt":
        return True
    try:
        k32 = ctypes.WinDLL("kernel32", use_last_error=True)
        k32.CreateMutexW.argtypes = [ctypes.c_void_p, ctypes.c_bool, ctypes.c_wchar_p]
        k32.CreateMutexW.restype = ctypes.c_void_p
        h = k32.CreateMutexW(None, False, MUTEX_NAME)
        if not h:
            return True
        _MUTEX_HANDLE = h
        return ctypes.get_last_error() != 183  # ERROR_ALREADY_EXISTS
    except Exception:
        return True


def pause_console():
    try:
        input("\n按回车键关闭这个窗口…")
    except Exception:
        pass


# ---------------------------------------------------------------- 基础日志 / JSON
def _now():
    return _dt.datetime.now().strftime("%Y-%m-%d %H:%M:%S")


def write_log(lines):
    try:
        LOG_TXT.write_text("\n".join(lines) + "\n", encoding="utf-8")
    except Exception:
        pass


def load_json(path, default):
    try:
        return json.loads(Path(path).read_text(encoding="utf-8"))
    except Exception:
        return default


def save_json(path, obj):
    try:
        path = Path(path)
        tmp = path.with_suffix(path.suffix + ".tmp")
        tmp.write_text(json.dumps(obj, ensure_ascii=False, indent=1), encoding="utf-8")
        os.replace(tmp, path)
    except Exception:
        pass


def write_json_strict(path, obj):
    path = Path(path)
    tmp = path.with_suffix(path.suffix + ".tmp")
    tmp.write_text(json.dumps(obj, ensure_ascii=False, indent=2), encoding="utf-8")
    os.replace(tmp, path)


# ---------------------------------------------------------------- 更新记录 / 回收站
def list_record_files():
    try:
        if not RECORDS_DIR.exists():
            return []
        files = [p for p in RECORDS_DIR.iterdir() if p.is_file() and p.name.startswith("更新_") and p.suffix.lower() == ".json"]
        files.sort(key=lambda p: (p.stat().st_mtime_ns, p.name))
        return files
    except Exception:
        return []


def load_latest_record():
    files = list_record_files()
    if not files:
        return None, None
    latest = files[-1]
    data = load_json(latest, None)
    if not isinstance(data, dict):
        return None, None
    return data, latest


def record_summary_line(rec, name):
    status = str(rec.get("status") or "未知状态")
    added = rec.get("synced_new_count")
    if added is None:
        added = len(rec.get("pushed_new") or [])
    removed = rec.get("removed_from_ipad_count", 0)
    failed = len(rec.get("converted_failed") or [])
    comp = rec.get("computer_library_count")
    comp_txt = ("%s 张" % comp) if comp is not None else "? 张"
    return "%s（%s：新增 %s 张，移除 %s 张，转换失败 %d 张，电脑壁纸库 %s）" % (name, status, added, removed, failed, comp_txt)


class _SHFILEOPSTRUCTW(ctypes.Structure):
    _fields_ = [
        ("hwnd", ctypes.c_void_p),
        ("wFunc", ctypes.c_uint),
        ("pFrom", ctypes.c_void_p),
        ("pTo", ctypes.c_void_p),
        ("fFlags", ctypes.c_ushort),
        ("fAnyOperationsAborted", ctypes.c_int),
        ("hNameMappings", ctypes.c_void_p),
        ("lpszProgressTitle", ctypes.c_void_p),
    ]


def _recycle_by_shfileoperation(path):
    """用 Windows Shell 的“删除到回收站”（FOF_ALLOWUNDO），不经过永久删除。"""
    try:
        if os.name != "nt":
            return False
        raw = str(Path(path).resolve())
        buf = ctypes.create_unicode_buffer(raw + "\0", len(raw) + 2)
        op = _SHFILEOPSTRUCTW()
        op.hwnd = None
        op.wFunc = 3  # FO_DELETE
        op.pFrom = ctypes.cast(buf, ctypes.c_void_p).value
        op.pTo = None
        # FOF_SILENT(0x4) | FOF_NOCONFIRMATION(0x10) | FOF_ALLOWUNDO(0x40) | FOF_NOERRORUI(0x400)
        op.fFlags = 0x0454
        op.fAnyOperationsAborted = 0
        op.hNameMappings = None
        op.lpszProgressTitle = None
        fn = ctypes.windll.shell32.SHFileOperationW
        fn.argtypes = [ctypes.POINTER(_SHFILEOPSTRUCTW)]
        fn.restype = ctypes.c_int
        rc = int(fn(ctypes.byref(op)))
        return rc == 0 and not op.fAnyOperationsAborted and not Path(path).exists()
    except Exception:
        return False


def _recycle_by_powershell(path):
    try:
        script = (
            "Add-Type -AssemblyName Microsoft.VisualBasic; "
            "[Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($env:WE_RECYCLE_PATH, "
            "'OnlyErrorDialogs', 'SendToRecycleBin')"
        )
        env = dict(os.environ)
        env["WE_RECYCLE_PATH"] = str(path)
        cp = subprocess.run(
            ["powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass", "-Command", script],
            env=env, timeout=30, creationflags=CREATE_NO_WINDOW,
        )
        return cp.returncode == 0 and not Path(path).exists()
    except Exception:
        return False


def recycle_file(path):
    """把单个文件移入 Windows 回收站；失败则返回 False（绝不永久删除）。"""
    path = Path(path)
    if not path.exists():
        return True
    if _recycle_by_shfileoperation(path):
        return True
    if _recycle_by_powershell(path):
        return True
    return not path.exists()


def write_record_and_rotate(record, log):
    """写本次更新记录；保留最近 2 份，更早的那份在本次（再下一次更新）后移入回收站。"""
    RECORDS_DIR.mkdir(parents=True, exist_ok=True)
    now = _dt.datetime.now()
    stamp = now.strftime("%Y%m%d-%H%M%S")
    path = RECORDS_DIR / ("更新_%s.json" % stamp)
    n = 2
    while path.exists():
        path = RECORDS_DIR / ("更新_%s_%d.json" % (stamp, n))
        n += 1
    record = dict(record)
    record["record_file"] = path.name
    record["recycled_records"] = []
    write_json_strict(path, record)
    files = list_record_files()
    recycled = []
    if len(files) > 2:
        for old in files[:-2]:
            if old == path:
                continue
            if recycle_file(old):
                recycled.append(old.name)
                log.append("旧的更新记录已移入回收站：%s（只保留最近 2 份记录）" % old.name)
            else:
                log.append("提示：旧更新记录 %s 没能移入回收站，暂时保留。" % old.name)
    if recycled:
        record["recycled_records"] = recycled
        try:
            write_json_strict(path, record)
        except Exception:
            pass
    return path, recycled


# ---------------------------------------------------------------- 路径 / 文件判断
def builtin_ids_set():
    builtin = load_json(BUILTIN_IDS_JSON, [])
    if not isinstance(builtin, list):
        return set()
    return {str(x) for x in builtin}


def local_image_path(wid):
    return WALLPAPERS / "images" / (wid + ".jpg")


def local_thumb_path(wid):
    return WALLPAPERS / "thumbs" / (wid + ".jpg")


def local_ready_strict(wid):
    """本地已经是一张转换合格、可以推给 iPad 的图片（转换脚本的原图阈值 12000 字节）。"""
    try:
        img = local_image_path(wid)
        thumb = local_thumb_path(wid)
        return img.exists() and img.stat().st_size >= 12000 and thumb.exists() and thumb.stat().st_size > 0
    except Exception:
        return False


def local_ready_sync(wid):
    try:
        img = local_image_path(wid)
        thumb = local_thumb_path(wid)
        return img.exists() and img.stat().st_size >= 4000 and thumb.exists() and thumb.stat().st_size > 0
    except Exception:
        return False


# ---------------------------------------------------------------- 转换脚本调用
def run_converter(log, extra_args, timeout=3600):
    """在当前可见控制台里运行 convert_wallpapers.ps1（输出直接继承控制台，实时显示）。"""
    if not CONVERT_PS1.exists():
        log.append("找不到转换脚本：%s" % CONVERT_PS1)
        return 1
    cmd = [
        "powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass",
        "-File", str(CONVERT_PS1),
    ] + [str(x) for x in extra_args]
    try:
        p = subprocess.Popen(cmd, cwd=str(ROOT))
        rc = p.wait(timeout=timeout)
        return rc
    except subprocess.TimeoutExpired:
        try:
            p.kill()
        except Exception:
            pass
        log.append("壁纸转换超时（超过 %d 分钟）。" % max(1, timeout // 60))
        return 124
    except Exception as e:
        log.append("壁纸转换脚本启动失败（%s）。" % str(e)[:80])
        return 1


def _bundled_demo_plan(log):
    """公开体验版：未安装 Wallpaper Engine 时，使用随包附带的原创「电脑同步示例」壁纸。"""
    data = load_json(WALLPAPERS / "manifest.json", None)
    items = []
    if isinstance(data, list):
        for it in data:
            if not isinstance(it, dict):
                continue
            wid = str(it.get("id") or "").strip()
            if not wid:
                continue
            items.append({
                "id": wid,
                "title": str(it.get("title") or wid),
                "desc": it.get("desc") or "",
                "workshopID": it.get("workshopID") or "",
                "sub": 0,
                "ts": 0,
            })
    if items:
        log.append("未检测到可用的 Wallpaper Engine：使用随包附带的 %d 张原创「电脑同步示例」壁纸（仅用于公开体验版演示）。" % len(items))
    return items


def scan_computer_library(log):
    """只扫描电脑端 Wallpaper Engine 壁纸库，返回清单（不渲染）。公开体验版在未安装 WE 时退回随包示例。"""
    fd, plan_path = tempfile.mkstemp(prefix="we_plan_", suffix=".json")
    os.close(fd)
    try:
        os.unlink(plan_path)
    except Exception:
        pass
    try:
        rc = run_converter(log, ["-PlanOnly", "-PlanJson", plan_path], timeout=180)
        if rc == 5:
            fb = _bundled_demo_plan(log)
            if fb:
                return fb
            raise SyncError(2, "未找到 Wallpaper Engine，且随包示例壁纸缺失（请重新解压完整的发布包）。")
        if rc != 0:
            raise SyncError(2, "扫描电脑端壁纸库失败（转换脚本返回码 %s）。" % rc)
        if not os.path.exists(plan_path):
            raise SyncError(
                2,
                "扫描电脑端壁纸库失败：没有拿到壁纸清单。\n"
                "可能另一个转换窗口正在运行，请等它结束后再双击一次。",
            )
        data = load_json(plan_path, None)
        if not isinstance(data, list):
            raise SyncError(2, "扫描电脑端壁纸库失败：壁纸清单格式不正确。")
        plan = []
        for it in data:
            if not isinstance(it, dict):
                continue
            wid = str(it.get("id") or "").strip()
            if not wid:
                continue
            plan.append({
                "id": wid,
                "title": str(it.get("title") or wid),
                "desc": it.get("desc") or "",
                "workshopID": it.get("workshopID") or "",
                "sub": it.get("sub") or 0,
                "ts": it.get("ts") or 0,
            })
        return plan
    finally:
        try:
            os.unlink(plan_path)
        except Exception:
            pass


def convert_missing_wallpapers(items, log):
    """只转换指定的缺失壁纸：把 ID 写入临时文件交给 -NeedIdsFile，避免命令行过长。"""
    if not items:
        return
    ids = [it["id"] for it in items]
    fd, need_path = tempfile.mkstemp(prefix="we_need_", suffix=".txt")
    os.close(fd)
    try:
        Path(need_path).write_text("\n".join(ids), encoding="utf-8")
        rc = run_converter(log, ["-NeedIdsFile", need_path], timeout=3600)
        if rc != 0:
            log.append("注意：转换脚本返回码 %s，下面会检查哪些壁纸实际转换成功。" % rc)
    finally:
        try:
            os.unlink(need_path)
        except Exception:
            pass


# ---------------------------------------------------------------- USB / iPad
async def find_target(ld):
    from pymobiledevice3.services.installation_proxy import InstallationProxyService

    apps = await InstallationProxyService(lockdown=ld).get_apps(application_type="Any")
    hits = []
    for bid, meta in apps.items():
        alt = str(meta.get("ALTBundleIdentifier") or "")
        name = str(meta.get("CFBundleDisplayName") or "")
        exe = str(meta.get("CFBundleExecutable") or "")
        if bid == APP_BUNDLE_BASE or alt == APP_BUNDLE_BASE or bid.startswith(APP_BUNDLE_BASE + ".") or name == "壁纸引擎" or exe == "WallpaperGallery":
            hits.append((bid, meta))
    if not hits:
        return None, None

    def ver_key(pair):
        meta = pair[1]
        v = str(meta.get("CFBundleShortVersionString") or "0")
        b = str(meta.get("CFBundleVersion") or "0")
        return [int(x) for x in re.findall(r"\d+", v + "." + b)]

    hits.sort(key=ver_key, reverse=True)
    return hits[0]


async def _open_ipad():
    """连接 USB 上安装了「壁纸引擎」的 iPad。返回 (dev, lockdown, meta, bid)。"""
    try:
        from pymobiledevice3.usbmux import list_devices
        from pymobiledevice3.lockdown import create_using_usbmux
    except Exception:
        raise SyncError(2, "本机缺少 USB 同步运行环境，无法连接 iPad。")

    try:
        devices = await list_devices()
    except Exception:
        raise SyncError(2, "USB 服务未就绪（没找到 Apple 驱动或连接线），请确认数据线插好、iPad 已解锁后重试。")
    usb_devs = [d for d in devices if getattr(d, "is_usb", True)]
    if not usb_devs:
        raise SyncError(2, "没有检测到通过 USB 数据线连接的 iPad。请插好数据线、解锁 iPad 后再双击一次。")

    for d in usb_devs:
        ld = None
        try:
            ld = await create_using_usbmux(serial=d.serial, autopair=True)
            bid, meta = await find_target(ld)
            if bid:
                return d, ld, meta, bid
        except Exception:
            pass
        if ld is not None:
            try:
                await ld.close()
            except Exception:
                pass
    raise SyncError(2, "已连接 iPad，但没有找到「壁纸引擎」App。请先在 iPad 上安装并打开一次。")


def _ensure_file_sharing(meta):
    ver = str(meta.get("CFBundleShortVersionString") or "")
    if not meta.get("UIFileSharingEnabled"):
        raise SyncError(
            3,
            "iPad 上的壁纸引擎还是旧版（%s），还没有开启 USB 文件共享。\n"
            "请最后用 Sideloadly 安装一次桌面的 WallpaperGallery.ipa（v6.5）；\n"
            "装好这一次之后，以后更新壁纸库就只需插线双击，不用再重装 App。" % (ver or "6.4 或更早"),
        )
    return ver or "未知版本"


def _house_arrest_error(e):
    low = str(e).lower()
    if any(k in low for k in ("locked", "password", "passcode", "trust")):
        return SyncError(2, "iPad 处于锁定状态，请解锁屏幕后重新双击一次。")
    return SyncError(
        2,
        "无法打开壁纸引擎的 USB 文件目录：%s\n请确认 iPad 已解锁、数据线稳定，然后再试一次。" % str(e)[:80],
    )


async def detect_docs_root(svc):
    """兼容 House Arrest VendDocuments 的不同路径呈现：优先 /Documents，退化为 /。"""
    for cand in ("/Documents", "/"):
        try:
            if await svc.exists(cand) and await svc.isdir(cand):
                await svc.listdir(cand)
                return cand
        except Exception:
            continue
    return "/Documents"


async def ensure_dir(svc, path):
    try:
        if await svc.exists(path):
            return
    except Exception:
        pass
    try:
        await svc.makedirs(path)
    except Exception:
        pass


async def remote_file_size(svc, path):
    try:
        st = await svc.stat(path)
        return int(st.get("st_size") or st.get("size") or 0)
    except Exception:
        return -1


async def read_ipad_library(log):
    """第 1 步：读取 iPad「壁纸引擎」里已有的：App 内置清单 + Documents/Synced 里真实存在的壁纸。"""
    from pymobiledevice3.services.house_arrest import HouseArrestService

    dev, ld, meta, bid = await _open_ipad()
    svc = None
    try:
        ver = _ensure_file_sharing(meta)
        try:
            svc = await HouseArrestService.create(lockdown=ld, bundle_id=bid, documents_only=True)
        except Exception as e:
            raise _house_arrest_error(e)
        docs_root = await detect_docs_root(svc)
        synced_dir = (docs_root.rstrip("/") or "") + "/Synced"
        manifest_remote = synced_dir + "/manifest.json"

        entries = []
        try:
            if await svc.exists(manifest_remote):
                raw = await svc.get_file_contents(manifest_remote)
                arr = json.loads(raw.decode("utf-8", errors="replace"))
                if isinstance(arr, list):
                    entries = [x for x in arr if isinstance(x, dict)]
        except Exception:
            entries = []

        valid = []
        missing_files = []
        seen = set()
        for it in entries:
            wid = str(it.get("id") or "").strip()
            if not wid or wid in seen:
                continue
            seen.add(wid)
            name = Path(str(it.get("path") or "")).name or (wid + ".jpg")
            rp = synced_dir + "/" + name
            rsz = await remote_file_size(svc, rp)
            if rsz > 0:
                norm = dict(it)
                norm["id"] = wid
                norm["path"] = "Synced/" + name
                valid.append(norm)
            else:
                missing_files.append({
                    "id": wid,
                    "title": str(it.get("title") or wid),
                    "path": rp,
                })

        return {
            "ver": ver,
            "bid": bid,
            "udid": str(getattr(ld, "udid", "") or getattr(dev, "serial", "")),
            "entries": entries,
            "valid_entries": valid,
            "valid_ids": [str(x["id"]) for x in valid],
            "missing_files": missing_files,
        }
    finally:
        if svc is not None:
            try:
                await svc.close()
            except Exception:
                pass
        try:
            await ld.close()
        except Exception:
            pass


async def sync_to_ipad(desired, files, log, dry_run=False, remove_entries=None):
    """第 4 步：把新增/改动的文件写入 iPad，删除已取消订阅的旧文件，并更新 Documents/Synced/manifest.json。"""
    remove_entries = remove_entries or []
    result = {
        "rc": 2, "added_ids": [], "updated_ids": [], "pushed_ids": [],
        "skipped": 0, "manifest_written": False, "final_ids": [], "prev_ids": [],
        "removed_ids": [], "remove_errors": [],
    }
    try:
        from pymobiledevice3.services.house_arrest import HouseArrestService
    except Exception:
        msg = "本机缺少 USB 同步运行环境，无法连接 iPad。"
        log.append(msg)
        result["error"] = msg
        return result

    try:
        dev, ld, meta, bid = await _open_ipad()
    except SyncError as e:
        log.append(e.msg)
        result["rc"] = e.code
        result["error"] = e.msg
        return result

    svc = None
    try:
        ver = _ensure_file_sharing(meta)
        if dry_run:
            log.append("检测到 iPad：壁纸引擎 %s，USB 文件共享已开启；dry-run 不写入。" % ver)
            result["rc"] = 0
            result["final_ids"] = [x["id"] for x in desired]
            return result

        log.append("检测到 iPad：壁纸引擎 %s，USB 文件共享已开启，正在写入…" % ver)
        try:
            svc = await HouseArrestService.create(lockdown=ld, bundle_id=bid, documents_only=True)
        except Exception as e:
            raise _house_arrest_error(e)

        docs_root = await detect_docs_root(svc)
        synced_dir = (docs_root.rstrip("/") or "") + "/Synced"
        thumbs_dir = synced_dir + "/thumbs"
        manifest_remote = synced_dir + "/manifest.json"

        prev_ids = []
        prev_manifest_raw = None
        try:
            if await svc.exists(manifest_remote):
                prev_manifest_raw = await svc.get_file_contents(manifest_remote)
                arr = json.loads(prev_manifest_raw.decode("utf-8", errors="replace"))
                if isinstance(arr, list):
                    prev_ids = list(dict.fromkeys(
                        str(x.get("id")) for x in arr if isinstance(x, dict) and x.get("id") is not None
                    ))
        except Exception:
            prev_ids = []
        prev_set = set(prev_ids)

        states = load_json(STATE_JSON, {})
        if not isinstance(states, dict):
            states = {}
        udid = str(getattr(ld, "udid", "") or getattr(dev, "serial", ""))
        dev_state = states.get(udid) if isinstance(states.get(udid), dict) else {}
        if not prev_manifest_raw:
            dev_state = {}

        want_ids = [str(x["id"]) for x in desired]
        result["prev_ids"] = prev_ids
        result["final_ids"] = want_ids

        if not desired and not remove_entries:
            log.append("没有需要写入 iPad 的电脑同步壁纸，也没有需要移除的已取消订阅壁纸。")
            result["rc"] = 0
            return result

        await ensure_dir(svc, synced_dir)
        await ensure_dir(svc, thumbs_dir)

        # 1) 先移除电脑端已经取消订阅 / 已不存在的电脑同步壁纸：删掉图片和缩略图，稍后清单也会重写
        removed_ids = []
        remove_errors = []
        for idx, ent in enumerate(remove_entries, 1):
            wid = str(ent.get("id") or "").strip()
            if not wid:
                continue
            log.append("  移除已取消订阅的壁纸 %d/%d：%s" % (idx, len(remove_entries), str(ent.get("title") or wid)))
            name = Path(str(ent.get("path") or "")).name or (wid + ".jpg")
            for rp in (synced_dir + "/" + name, thumbs_dir + "/" + name):
                try:
                    if await svc.exists(rp):
                        await svc.rm(rp)
                except Exception as e:
                    remove_errors.append({"id": wid, "path": rp, "error": str(e)[:80]})
            if isinstance(dev_state, dict):
                dev_state.pop(wid, None)
            removed_ids.append(wid)
        if remove_errors:
            log.append("  注意：有 %d 个旧文件没能删掉，但已从清单移除，iPad 上不会再显示它们。" % len(remove_errors))

        titles = {str(x["id"]): str(x.get("title") or x["id"]) for x in desired}
        actions = []
        skipped = 0
        for wid, img, thumb in files:
            need_push = False
            if wid not in prev_set:
                need_push = True
            else:
                rec = dev_state.get(wid) if isinstance(dev_state, dict) else None
                try:
                    st_img = img.stat()
                except Exception:
                    skipped += 1
                    continue
                if isinstance(rec, dict) and int(rec.get("size") or -1) == st_img.st_size and int(rec.get("mtime") or -1) == st_img.st_mtime_ns:
                    rsz = await remote_file_size(svc, synced_dir + "/" + wid + ".jpg")
                    need_push = (rsz != st_img.st_size)
                else:
                    rsz = await remote_file_size(svc, synced_dir + "/" + wid + ".jpg")
                    need_push = (rsz != st_img.st_size)
            if need_push:
                actions.append((wid, img, thumb, wid not in prev_set))
            else:
                skipped += 1

        pushed = []
        added_ids = []
        updated_ids = []
        for idx, (wid, img, thumb, is_new) in enumerate(actions, 1):
            log.append("  写入第 %d/%d 张：%s" % (idx, len(actions), titles.get(wid, wid)))
            await svc.push(str(img), synced_dir + "/" + wid + ".jpg", progress_bar=False)
            if thumb is not None and thumb.exists():
                await svc.push(str(thumb), thumbs_dir + "/" + wid + ".jpg", progress_bar=False)
            try:
                st = img.stat()
                dev_state[wid] = {"size": st.st_size, "mtime": st.st_mtime_ns}
            except Exception:
                pass
            pushed.append(wid)
            if is_new:
                added_ids.append(wid)
            else:
                updated_ids.append(wid)

        manifest_text = json.dumps(desired, ensure_ascii=False, indent=1)
        need_manifest = True
        if prev_manifest_raw is not None:
            try:
                old_arr = json.loads(prev_manifest_raw.decode("utf-8", errors="replace"))
                old_ids = [str(x.get("id")) for x in old_arr if isinstance(x, dict) and x.get("id") is not None]
                if old_ids == want_ids and isinstance(old_arr, list) and all(
                    isinstance(x, dict) and x.get("title") is not None and x.get("path") for x in old_arr
                ):
                    old_sig = json.dumps(old_arr, ensure_ascii=False, sort_keys=True)
                    new_sig = json.dumps(desired, ensure_ascii=False, sort_keys=True)
                    need_manifest = (old_sig != new_sig)
            except Exception:
                need_manifest = True
        if need_manifest:
            log.append("  更新 iPad 上的壁纸清单…")
            tmp = tempfile.NamedTemporaryFile("w", encoding="utf-8", suffix=".json", delete=False)
            try:
                tmp.write(manifest_text)
                tmp.close()
                await svc.push(tmp.name, manifest_remote, progress_bar=False)
            finally:
                try:
                    os.unlink(tmp.name)
                except Exception:
                    pass

        states[udid] = dev_state
        save_json(STATE_JSON, states)

        added = len(added_ids)
        updated = len(updated_ids)
        if added == 0 and updated == 0 and not removed_ids and not need_manifest:
            log.append("已是最新：iPad 上已有 %d 张电脑同步壁纸，没有新增，也没有需要移除的已取消订阅壁纸。" % len(want_ids))
        else:
            parts = []
            if added:
                parts.append("新增 %d 张" % added)
            if updated:
                parts.append("更新 %d 张" % updated)
            if removed_ids:
                parts.append("移除已取消订阅 %d 张" % len(removed_ids))
            if not parts:
                parts.append("清单已刷新")
            log.append("已更新到 iPad：%s，电脑同步壁纸共 %d 张。切回「壁纸引擎」即可看到变化。" % ("、".join(parts), len(want_ids)))

        result.update({
            "rc": 0,
            "added_ids": added_ids,
            "updated_ids": updated_ids,
            "pushed_ids": pushed,
            "skipped": skipped,
            "manifest_written": bool(need_manifest),
            "final_ids": want_ids,
            "prev_ids": prev_ids,
            "ver": ver,
            "removed_ids": removed_ids,
            "remove_errors": remove_errors,
        })
        return result
    except SyncError as e:
        log.append(e.msg)
        result["rc"] = e.code
        result["error"] = e.msg
        return result
    except Exception as e:
        msg = "同步失败：%s\n请确认 iPad 已解锁、数据线连接稳定。" % str(e)[:120]
        log.append(msg)
        result["rc"] = 2
        result["error"] = str(e)[:200]
        return result
    finally:
        if svc is not None:
            try:
                await svc.close()
            except Exception:
                pass
        try:
            await ld.close()
        except Exception:
            pass


# ---------------------------------------------------------------- 对比 / 组装清单
def build_desired_payload(plan, builtin_ids, remote_valid_entries):
    """按电脑壁纸库顺序组装要放进 iPad「电脑同步」的清单。

    - 只把不在 App 内置清单里的壁纸放到 Documents/Synced；
    - 本地图片已转换好（>=4KB 且有缩略图）的才写入/推送；
    - 仍然订阅、但电脑本地暂时缺图（转换失败/缺文件）且 iPad 上已有的壁纸，保留在清单里先不删；
    - 电脑端已经取消订阅 / 已不在壁纸库里的旧同步壁纸不会进入 desired，由调用方作为 remove_entries 从 iPad 移除。
    """
    desired = []
    files = []
    kept_local_missing = []
    remote_by_id = {}
    for re_it in remote_valid_entries:
        rid = str(re_it.get("id") or "").strip()
        if rid and rid not in remote_by_id:
            remote_by_id[rid] = re_it

    for it in plan:
        wid = str(it.get("id") or "").strip()
        if not wid or wid in builtin_ids:
            continue
        img = local_image_path(wid)
        thumb = local_thumb_path(wid)
        ready = False
        try:
            ready = img.exists() and img.stat().st_size >= 4000 and thumb.exists() and thumb.stat().st_size > 0
        except Exception:
            ready = False
        if not ready:
            # 仍订阅但本地暂时没有可用图片：若 iPad 上已有，先保留不删，等下次转换成功再更新
            re_it = remote_by_id.get(wid)
            if re_it is not None:
                name = Path(str(re_it.get("path") or "")).name or (wid + ".jpg")
                item = {
                    "id": wid,
                    "title": str(re_it.get("title") or it.get("title") or wid),
                    "kind": "image",
                    "path": "Synced/" + name,
                }
                for k in ("tags", "desc", "workshopID", "width", "height"):
                    if re_it.get(k) is not None:
                        item[k] = re_it.get(k)
                desired.append(item)
                kept_local_missing.append(wid)
            continue
        item = {
            "id": wid,
            "title": str(it.get("title") or wid),
            "kind": "image",
            "path": "Synced/" + wid + ".jpg",
            "width": 2360,
            "height": 1640,
        }
        if it.get("desc"):
            item["desc"] = str(it.get("desc"))
        if it.get("workshopID"):
            item["workshopID"] = str(it.get("workshopID"))
        desired.append(item)
        files.append((wid, img, thumb))

    return desired, files, kept_local_missing


def _short_titles(items, limit=6):
    titles = [str(x.get("title") or x.get("id") or "") for x in items]
    if len(titles) > limit:
        return "、".join(titles[:limit]) + " 等 %d 张" % len(titles)
    return "、".join(titles)


# ---------------------------------------------------------------- 主流程
def main():
    parser = argparse.ArgumentParser(add_help=True)
    parser.add_argument("--apply", action="store_true", help="对比并更新 iPad（默认就是此模式）")
    parser.add_argument("--skip-convert", action="store_true", help="跳过转换（排查用）")
    parser.add_argument("--dry-run", action="store_true", help="只读取与对比，不转换、不写入")
    parser.add_argument("--pause", action="store_true", help="结束后等待按回车再关闭窗口")
    args = parser.parse_args()
    if not args.apply and not args.dry_run:
        args.apply = True

    set_console_title()
    if not acquire_single_instance():
        say("")
        say("已经有一个“一键更新到 iPad”在运行了，请不要重复点击，等那个窗口完成即可。")
        say("（重复启动会同时操作 Wallpaper Engine，容易让它卡死/重启，所以这里自动拦住了。）")
        if args.pause:
            pause_console()
        return 0

    started = time.time()
    start_dt = _dt.datetime.now()
    log = ConsoleLog()
    log.append("壁纸引擎（公开体验版）· USB 一键更新    %s" % _now())
    log.append("流程：先读取 iPad 壁纸库 → 对照电脑 Wallpaper Engine 壁纸库（未安装 WE 时使用随包示例）→ 只转换缺少的新壁纸 → USB 写入，并移除已取消订阅的旧壁纸。")
    log.append("提示：更新期间请保持 iPad 解锁并通过数据线连着电脑，不要重复双击快捷方式。")

    builtin_ids = builtin_ids_set()
    prev_rec, prev_name = load_latest_record()
    prev_summary = record_summary_line(prev_rec, prev_name.name if prev_name else "") if prev_rec else "无"
    if prev_rec:
        log.append("参考上次更新记录：%s" % prev_summary)
    else:
        log.append("参考上次更新记录：暂无（这是第一份更新记录）。")

    def finish(rc, log_lines=None):
        secs = time.time() - started
        log.append("")
        log.append("用时 %.0f 秒。" % secs)
        if rc == 0:
            log.append("状态：完成")
        elif rc == 4:
            log.append("状态：部分完成（有壁纸转换失败，已记入本次更新记录，下次更新会自动重试）")
        elif rc == 3:
            log.append("状态：需要一次性安装 v6.5")
        else:
            log.append("状态：未完成（可解锁 iPad / 检查数据线后再双击一次）")
        write_log(log_lines if log_lines is not None else log)
        if args.pause:
            pause_console()
        return rc

    # ---------- [1/4] 读取 iPad 壁纸库 ----------
    log.append("")
    log.append("[1/4] 读取 iPad「壁纸引擎」里已有的壁纸库（请保持解锁并连着数据线）…")
    try:
        ipad = asyncio.run(read_ipad_library(log))
    except SyncError as e:
        log.append(e.msg)
        return finish(e.code)

    remote_valid = ipad["valid_entries"]
    remote_ids = list(dict.fromkeys(ipad["valid_ids"]))
    remote_id_set = set(remote_ids)
    ipad_library_ids = set(builtin_ids) | remote_id_set
    log.append("iPad 壁纸库：内置 %d 张 + 电脑同步 %d 张 = %d 张（App %s）。" % (
        len(builtin_ids), len(remote_ids), len(ipad_library_ids), ipad["ver"]))
    if ipad["missing_files"]:
        log.append("注意：iPad 清单里有 %d 张图片文件缺失，本次会补回。" % len(ipad["missing_files"]))

    prev_synced = None
    prev_matches = None
    prev_missing_since = []
    prev_failed_ids = []
    if prev_rec:
        ps = prev_rec.get("ipad_synced_ids_after")
        if isinstance(ps, list):
            prev_synced = [str(x) for x in ps]
            lost = [x for x in prev_synced if x not in remote_id_set]
            gained = [x for x in remote_ids if x not in set(prev_synced)]
            prev_missing_since = lost
            prev_matches = (not lost and not gained)
            if prev_matches:
                log.append("对照上次记录：iPad 上的电脑同步壁纸和上次记录一致（%d 张）。" % len(prev_synced))
            else:
                if lost:
                    log.append("对照上次记录：iPad 上少了 %d 张（可能删过/重装过），本次会检查并补回。" % len(lost))
                if gained:
                    log.append("对照上次记录：iPad 上多了 %d 张（不是上次记录写入的）。" % len(gained))
        cf = prev_rec.get("converted_failed")
        if isinstance(cf, list):
            for x in cf:
                if isinstance(x, dict) and x.get("id"):
                    prev_failed_ids.append(str(x["id"]))
                elif isinstance(x, str) and x.strip():
                    prev_failed_ids.append(x.strip().split()[0])

    # ---------- [2/4] 扫描电脑壁纸库并对比 ----------
    log.append("")
    log.append("[2/4] 读取电脑端 Wallpaper Engine 壁纸库并对比…")
    try:
        plan = scan_computer_library(log)
    except SyncError as e:
        log.append(e.msg)
        return finish(e.code)

    plan_ids = {str(x["id"]) for x in plan}
    nonbuiltin_plan = [x for x in plan if str(x["id"]) not in builtin_ids]
    missing = [x for x in plan if str(x["id"]) not in ipad_library_ids]
    missing_ids = [str(x["id"]) for x in missing]
    missing_set = set(missing_ids)

    # 找出 iPad「电脑同步」里已经不在电脑端壁纸库（已取消订阅 / 已移除）的旧壁纸，本次需要从 iPad 移除
    remote_valid_map = {str(x["id"]): x for x in remote_valid if x.get("id") is not None}
    remote_entry_by_id = {}
    for ent in ipad["entries"]:
        wid = str(ent.get("id") or "").strip()
        if wid and wid not in remote_entry_by_id:
            remote_entry_by_id[wid] = ent
    to_remove = []
    for wid, ent in remote_entry_by_id.items():
        if (wid in plan_ids) and (wid not in builtin_ids):
            continue
        src = remote_valid_map.get(wid) or ent
        to_remove.append({
            "id": wid,
            "title": str(src.get("title") or ent.get("title") or wid),
            "path": str(src.get("path") or ("Synced/" + wid + ".jpg")),
        })

    log.append("电脑壁纸库 %d 张（其中非内置 %d 张需要放到 iPad 的「电脑同步」里）。" % (len(plan), len(nonbuiltin_plan)))
    if to_remove:
        log.append("对照 iPad 壁纸库：iPad 缺少 %d 张；另有 %d 张电脑端已取消订阅/已移除，本次会从 iPad 移除（保存到「我的图片」的不受影响）。" % (
            len(missing), len(to_remove)))
        log.append("iPad 上已取消订阅的壁纸：%s" % _short_titles(to_remove, 8))
    else:
        log.append("对照 iPad 壁纸库：iPad 缺少 %d 张；没有需要移除的已取消订阅壁纸。" % len(missing))

    already_ready = [it for it in missing if local_ready_strict(str(it["id"]))]
    need_convert = [it for it in missing if not local_ready_strict(str(it["id"]))]
    if missing:
        log.append("iPad 缺少的壁纸：%s" % _short_titles(missing))
        log.append("其中：本地已经转换好 %d 张（不用再渲染）；需要新转换 %d 张。" % (len(already_ready), len(need_convert)))
    else:
        log.append("电脑壁纸库里没有 iPad 缺少的壁纸。")

    if prev_failed_ids:
        retry = [x for x in prev_failed_ids if x in missing_set]
        if retry:
            log.append("上次记录里转换失败的 %d 张，这次会自动重试。" % len(retry))

    if args.dry_run:
        log.append("")
        log.append("dry-run：只读取与对比，不转换、不写入、不删除、不生成更新记录。")
        return finish(0)

    # ---------- [3/4] 只转换 iPad 缺少的新壁纸 ----------
    converted_ok = []
    converted_failed = []
    log.append("")
    if args.skip_convert:
        log.append("[3/4] 已跳过壁纸转换。")
        for it in need_convert:
            converted_failed.append({"id": str(it["id"]), "title": str(it["title"]), "reason": "跳过转换"})
    elif need_convert:
        log.append("[3/4] 只转换 iPad 缺少、且本地还没转换好的 %d 张壁纸：" % len(need_convert))
        log.append("      %s" % _short_titles(need_convert, 8))
        log.append("      （会弹出 Wallpaper Engine 预览窗口，属于正常现象；iPad 已有的壁纸不会重跑）")
        convert_missing_wallpapers(need_convert, log)
        for it in need_convert:
            wid = str(it["id"])
            if local_ready_strict(wid):
                converted_ok.append(wid)
            else:
                converted_failed.append({"id": wid, "title": str(it["title"]), "reason": "转换失败（本地没有生成图片）"})
        log.append("新壁纸转换完成 %d 张，失败 %d 张。" % (len(converted_ok), len(converted_failed)))
    else:
        log.append("[3/4] 需要补进 iPad 的壁纸本地都已经转换好，跳过 Wallpaper Engine 渲染。")

    # 防止遗漏：iPad 缺少的壁纸里，仍有本地没有可用图片的，记到失败列表
    failed_id_set = {str(x["id"]) for x in converted_failed}
    for it in missing:
        wid = str(it["id"])
        if wid not in failed_id_set and not local_ready_sync(wid):
            failed_id_set.add(wid)
            converted_failed.append({"id": wid, "title": str(it["title"]), "reason": "本地缺少可用图片"})

    # ---------- [4/4] 写入 iPad（只写新增/改动，并移除已取消订阅的旧壁纸） ----------
    log.append("")
    final_ids = list(remote_ids)
    pushed_new = []
    pushed_updated = []
    skipped_sync = 0
    manifest_written = False
    kept_local_missing = []
    removed_ids = []
    remove_errors = []
    sync_rc = 0
    sync_error = None

    if not missing and not to_remove:
        log.append("[4/4] 电脑壁纸库里没有 iPad 缺少的壁纸，也没有已取消订阅的同步壁纸，无需转换或写入。")
    else:
        desired, files, kept_local_missing = build_desired_payload(plan, builtin_ids, remote_valid)
        action_parts = []
        if missing:
            action_parts.append("写入新增/改动")
        if to_remove:
            action_parts.append("移除已取消订阅")
        log.append("[4/4] 通过 USB 更新 iPad 的电脑同步壁纸（%s；不重装 App）…" % "、".join(action_parts))
        res = asyncio.run(sync_to_ipad(desired, files, log, remove_entries=to_remove))
        sync_rc = int(res.get("rc", 2))
        sync_error = res.get("error")
        if sync_rc == 0:
            final_ids = list(res.get("final_ids") or [])
            pushed_new = list(res.get("added_ids") or [])
            pushed_updated = list(res.get("updated_ids") or [])
            skipped_sync = int(res.get("skipped") or 0)
            manifest_written = bool(res.get("manifest_written"))
            removed_ids = list(res.get("removed_ids") or [])
            remove_errors = list(res.get("remove_errors") or [])
        if kept_local_missing:
            log.append("有 %d 张仍订阅但电脑本地暂时缺图的壁纸，先保留在 iPad 上不删。" % len(kept_local_missing))

    # ---------- 状态 / 更新记录 ----------
    final_ids = list(dict.fromkeys(str(x) for x in final_ids))
    final_set = set(final_ids)
    synced_missing_ids = [wid for wid in missing_ids if wid in final_set] if sync_rc == 0 else []
    failed_sorted = sorted(failed_id_set)
    if sync_rc != 0:
        status = "未完成（写入 iPad 失败）"
        rc = sync_rc
    elif failed_id_set:
        status = "部分完成（有 %d 张新壁纸未成功）" % len(failed_id_set)
        rc = 4
    else:
        status = "完成"
        rc = 0

    finished_iso = _dt.datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    elapsed = round(time.time() - started, 1)
    record = {
        "record_version": 2,
        "started_at": start_dt.strftime("%Y-%m-%d %H:%M:%S"),
        "finished_at": finished_iso,
        "elapsed_seconds": elapsed,
        "status": status,
        "ipad_app_version": ipad["ver"],
        "ipad_builtin_count": len(builtin_ids),
        "ipad_synced_before_count": len(remote_ids),
        "ipad_library_before_count": len(ipad_library_ids),
        "ipad_synced_ids_before": sorted(remote_ids),
        "computer_library_count": len(plan),
        "computer_nonbuiltin_count": len(nonbuiltin_plan),
        "missing_on_ipad_before": [{"id": str(x["id"]), "title": str(x["title"])} for x in missing],
        "already_converted_locally": [str(x["id"]) for x in already_ready],
        "converted_ok": converted_ok,
        "converted_failed": converted_failed,
        "pushed_new": pushed_new,
        "pushed_new_count": len(pushed_new),
        "pushed_updated": pushed_updated,
        "pushed_updated_count": len(pushed_updated),
        "synced_new_count": len(synced_missing_ids),
        "synced_missing_ids": synced_missing_ids,
        "removed_unsubscribed_planned": [{"id": str(x["id"]), "title": str(x["title"])} for x in to_remove],
        "removed_from_ipad": removed_ids,
        "removed_from_ipad_count": len(removed_ids),
        "remove_errors": remove_errors,
        "kept_local_missing_ids": kept_local_missing,
        "skipped_up_to_date_count": skipped_sync,
        "manifest_refreshed": manifest_written,
        "ipad_synced_after_count": len(final_ids),
        "ipad_synced_ids_after": final_ids,
        "ipad_library_after_count": len(builtin_ids | set(final_ids)),
        "previous_record": None,
        "previous_summary": None,
        "ipad_matches_previous_record": prev_matches,
        "ipad_missing_since_previous": prev_missing_since,
        "sync_rc": sync_rc,
        "sync_error": sync_error,
    }
    if prev_rec:
        record["previous_record"] = prev_name.name if prev_name else None
        record["previous_summary"] = prev_summary

    log.append("")
    log.append("本次更新记录：用时 %.1f 秒；iPad 同步壁纸 %d 张；本次补进 %d 张、移除 %d 张；转换失败 %d 张。" % (
        elapsed, len(final_ids), len(synced_missing_ids), len(removed_ids), len(failed_id_set)))

    try:
        rec_path, recycled = write_record_and_rotate(record, log)
        log.append("更新记录已保存：更新记录\\%s（保留最近 2 份，更早的在再下一次更新后移入回收站）" % rec_path.name)
    except Exception as e:
        log.append("提示：更新记录保存失败（%s）。" % str(e)[:80])

    return finish(rc)


if __name__ == "__main__":
    sys.exit(main())