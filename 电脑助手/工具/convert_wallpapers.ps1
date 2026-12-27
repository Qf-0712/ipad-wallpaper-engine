# 把 Wallpaper Engine 里的「场景」壁纸逐一在临时窗口里渲染出来，再智能裁成 iPad 10 的 2360×1640 静态图片。
# 公开体验版：仅用于用户个人合法订阅内容的转换；不包含任何第三方壁纸；未安装 WE 时返回码 5（由 ipad_sync 使用随包示例）。
# v6.2（电脑助手 v7 整合版 · 文件挪到 工具\ 子目录，输出仍是上级目录的 wallpapers\）：
#   1) 先用 RePKG（RePKG.Neo 自带的解包内核）读取壁纸的 scene.json，得到作者设计的画面比例（orthogonalprojection 宽高）；
#   2) 如果壁纸带「时间 / 日期」文字图层：把壁纸解包一份到缓存目录，删掉这些文字图层再用副本渲染（不改电脑里的原壁纸），所以 iPad 图上不会出现时间；
#   3) 按「设计比例」建渲染窗口（16:9 的壁纸就用 1920×1080），把作者完整构图渲染下来，不被提前裁掉；
#   4) 再用显著性算法（边缘 + 与底色差异 + 肤色/人物区域）给画面每列打分，滑动裁剪窗，挑「重点内容保留最多」的位置裁成 2360×1640；
#   5) 清单顺序 = 电脑端 Wallpaper Engine「已安装」列表的「订阅日期」顺序（最新订阅的排最前）：
#      读 Steam 的 userdata\<账号>\ugc\431960_subscriptions.vdf 里每个工坊条目的 time_subscribed（按它从大到小）；
#      没有订阅记录的条目（已退订但文件还在）用 appworkshop_431960.acf 的 timeupdated 兜底；
#      Wallpaper Engine 自带的示例壁纸（defaultprojects）不再收录，需要时加 -IncludeBuiltin；
#   6) 同时生成网格缩略图 thumbs/。
# 用法（一般不用手动跑：双击上级目录的「启动壁纸引擎助手.bat」，在菜单里按 2 转换新增 / 按 3 全部重转）：
#   python ..\助手.py convert          增量转换
#   python ..\助手.py full             全部重转（-Force）
# 也可直接：powershell -NoProfile -ExecutionPolicy Bypass -File 工具\convert_wallpapers.ps1
# 可加参数：-SettleMs 4500（每张壁纸加载后等待毫秒）  -Force（覆盖已转换的）  -Only 1520891280（只转某一张）
param(
    # 公开体验版：默认留空，自动检测 Steam 注册表 / libraryfolders.vdf 中的 Wallpaper Engine 路径
    [string]$WorkshopDir = '',
    [string]$WEDir = '',
    [string]$AcfPath = '',
    [int]$Width = 2360,
    [int]$Height = 1640,
    [int]$Quality = 86,
    [int]$MaxWinW = 1920,
    [int]$MaxWinH = 1080,
    [int]$ThumbW = 560,
    [int]$SettleMs = 2500,
    [int]$Limit = 0,
    [string]$Only = '',
    [string]$OutDir = '',
    [string]$RepkgDir = '',
    [string]$DotnetExe = '',
    [switch]$Force,
    [switch]$IncludeBuiltin,
    [string]$NeedIds = '',
    [string]$NeedIdsFile = '',
    [string]$PlanJson = '',
    [switch]$PlanOnly
)

$ErrorActionPreference = 'Stop'

# 公开体验版：自动检测 Wallpaper Engine 安装位置（Steam 注册表、libraryfolders.vdf、常见路径）
if (-not $WorkshopDir -or -not $WEDir) {
    $steamRoots = @()
    foreach ($regPath in @('HKCU:\Software\Valve\Steam', 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam')) {
        try {
            $sp = [string](Get-ItemProperty -Path $regPath -ErrorAction SilentlyContinue).SteamPath
            if ($sp) { $sp = $sp -replace '/', '\'; if ($steamRoots -notcontains $sp) { $steamRoots += $sp } }
        } catch {}
    }
    foreach ($sp in @('C:\Program Files (x86)\Steam', 'C:\Program Files\Steam', 'D:\Steam')) {
        if ($steamRoots -notcontains $sp) { $steamRoots += $sp }
    }
    $libs = @()
    foreach ($sr in $steamRoots) {
        if ($sr -and ($libs -notcontains $sr)) { $libs += $sr }
        $vf = Join-Path $sr 'steamapps\libraryfolders.vdf'
        if (Test-Path -LiteralPath $vf) {
            try {
                $vt = Get-Content -LiteralPath $vf -Raw -ErrorAction SilentlyContinue
                foreach ($mm in [regex]::Matches($vt, '"path"\s+"([^"]+)"')) {
                    $lp = $mm.Groups[1].Value -replace '\\\\', '\'
                    if ($lp -and ($libs -notcontains $lp)) { $libs += $lp }
                }
            } catch {}
        }
    }
    foreach ($lib in $libs) {
        if (-not $WEDir) {
            $cand = Join-Path $lib 'steamapps\common\wallpaper_engine'
            if (Test-Path -LiteralPath (Join-Path $cand 'wallpaper64.exe')) { $WEDir = $cand }
        }
        if (-not $WorkshopDir) {
            $cand = Join-Path $lib 'steamapps\workshop\content\431960'
            if (Test-Path -LiteralPath $cand) { $WorkshopDir = $cand }
        }
    }
    if (-not $WEDir -and $env:WEIPAD_WE_DIR) { $WEDir = $env:WEIPAD_WE_DIR }
    if (-not $WorkshopDir -and $WEDir) {
        $libDerived = Split-Path (Split-Path (Split-Path $WEDir -Parent) -Parent) -Parent
        if ($libDerived) { $WorkshopDir = Join-Path $libDerived 'steamapps\workshop\content\431960' }
    }
    if (-not $WEDir) { $WEDir = 'C:\Program Files (x86)\Steam\steamapps\common\wallpaper_engine' }
    if (-not $WorkshopDir) { $WorkshopDir = 'C:\Program Files (x86)\Steam\steamapps\workshop\content\431960' }
    Write-Output ("[convert] 自动检测: WE=" + $WEDir + " ; Workshop=" + $WorkshopDir)
}

# 单实例保护：同一时间只允许一个转换脚本运行。
# 之前“一键更新”没有窗口又没有任何提示，连续点了几次会同时起多个转换进程，
# 一起操作同一个 WEShot 预览窗口和 closeWallpaper，把 Wallpaper Engine 搞得频繁死机重启。
try {
    $script:ConvertMutex = New-Object System.Threading.Mutex($false, 'Local\WeiPadWallpaperConvert')
    if (-not $script:ConvertMutex.WaitOne(0)) {
        Write-Output '[convert] 已经有一个壁纸转换 / 一键更新在运行，本次不重复启动。'
        exit 0
    }
} catch { $script:ConvertMutex = $null }

Add-Type -AssemblyName System.Drawing

# 本脚本在 <电脑助手>\工具\ 里：输出目录默认是上级目录的 wallpapers\，repkg_cli 就在脚本旁边的 工具\repkg_cli
$HelperRoot = Split-Path -Parent $PSScriptRoot
if (-not $OutDir) { $OutDir = Join-Path $HelperRoot 'wallpapers' }
if (-not $RepkgDir) { $RepkgDir = Join-Path $PSScriptRoot 'repkg_cli' }
$imgDir = Join-Path $OutDir 'images'
$thumbDir = Join-Path $OutDir 'thumbs'
New-Item -ItemType Directory -Path $imgDir -Force | Out-Null
New-Item -ItemType Directory -Path $thumbDir -Force | Out-Null

$WE64 = ($WEDir.TrimEnd('\') + '\wallpaper64.exe')
if (-not (Test-Path -LiteralPath $WE64)) {
    Write-Output ("[convert] 未找到 Wallpaper Engine（" + $WE64 + "）。公开体验版将使用随包附带的 4 张原创电脑同步示例壁纸；如需转换自己的壁纸，请先安装 Wallpaper Engine（并确保 Steam 库路径可被自动检测）。")
    exit 5
}

Add-Type @"
using System; using System.Text; using System.Runtime.InteropServices; using System.Drawing;
public class WEShotNative {
  public delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc p, IntPtr l);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr hwnd, IntPtr hdcBlt, uint flags);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
  public static IntPtr Find(string title) {
    IntPtr found = IntPtr.Zero;
    EnumWindows((h,l) => { var t=new StringBuilder(256); GetWindowText(h,t,256); if (t.ToString()==title && IsWindowVisible(h)) { found = h; return false; } return true; }, IntPtr.Zero);
    return found;
  }
  public static bool Rect(IntPtr h, out int w, out int ht) {
    RECT r; GetWindowRect(h, out r); w = r.R - r.L; ht = r.B - r.T; return w > 0 && ht > 0;
  }
}
public static class WEShotImg {
  static void SaveJpg(Bitmap bmp, int quality, string path) {
    System.Drawing.Imaging.ImageCodecInfo jpg = null;
    foreach (var e in System.Drawing.Imaging.ImageCodecInfo.GetImageEncoders()) { if (e.MimeType == "image/jpeg") { jpg = e; break; } }
    var ep = new System.Drawing.Imaging.EncoderParameters(1);
    ep.Param[0] = new System.Drawing.Imaging.EncoderParameter(System.Drawing.Imaging.Encoder.Quality, (long)quality);
    bmp.Save(path, jpg, ep);
  }
  static void Prep(Graphics g) {
    g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.HighQualityBicubic;
    g.PixelOffsetMode = System.Drawing.Drawing2D.PixelOffsetMode.HighQuality;
    g.CompositingQuality = System.Drawing.Drawing2D.CompositingQuality.HighQuality;
    g.SmoothingMode = System.Drawing.Drawing2D.SmoothingMode.HighQuality;
  }
  static void DrawCropped(Graphics g, Bitmap src, int dx, int dy, int dw, int dh, int cx, int cy, int cw, int ch) {
    using (var ia = new System.Drawing.Imaging.ImageAttributes()) {
      ia.SetWrapMode(System.Drawing.Drawing2D.WrapMode.TileFlipXY);
      g.DrawImage(src, new Rectangle(dx, dy, dw, dh), cx, cy, cw, ch, GraphicsUnit.Pixel, ia);
    }
  }
  // 从母版里裁出 (cx,cy,cw,ch) 的区域，缩放到 dstW x dstH 保存，并生成缩略图
  public static bool CropResizeSave(Bitmap src, int cx, int cy, int cw, int ch, int dstW, int dstH, int quality, string path, string thumbPath, int thumbW) {
    using (var dst = new Bitmap(dstW, dstH, System.Drawing.Imaging.PixelFormat.Format24bppRgb)) {
      using (var g = Graphics.FromImage(dst)) {
        Prep(g);
        DrawCropped(g, src, 0, 0, dstW, dstH, cx, cy, cw, ch);
      }
      SaveJpg(dst, quality, path);
    }
    if (!string.IsNullOrEmpty(thumbPath)) {
      int tw = thumbW;
      int th = (int)Math.Round((double)thumbW * dstH / dstW);
      using (var tb = new Bitmap(tw, th, System.Drawing.Imaging.PixelFormat.Format24bppRgb)) {
        using (var g2 = Graphics.FromImage(tb)) {
          Prep(g2);
          DrawCropped(g2, src, 0, 0, tw, th, cx, cy, cw, ch);
        }
        SaveJpg(tb, 80, thumbPath);
      }
    }
    return true;
  }
  public static bool LooksRendered(Bitmap bmp) {
    long sum = 0; int n = 0;
    for (int y = 10; y < bmp.Height; y += 37) for (int x = 10; x < bmp.Width; x += 41) {
      var c = bmp.GetPixel(x, y); sum += (c.R + c.G + c.B); n++;
    }
    return n > 0 ? (sum / (double)n) > 8.0 : false;
  }
  static float Lum(float[] R, float[] G, float[] B, int i) { return 0.299f * R[i] + 0.587f * G[i] + 0.114f * B[i]; }
  // 显著性智能选位：沿一个方向滑动长度为 cropLen 的裁剪窗，挑「重要内容保留最多」的位置。
  // horizontal=true 时左右滑动（裁宽度方向），false 时上下滑动（裁高度方向）。keptRatio 返回窗口内重要内容占全图重要内容的比例。
  public static int BestOffset(Bitmap bmp, int cropLen, bool horizontal, out double keptRatio) {
    keptRatio = 1.0;
    int W = bmp.Width, H = bmp.Height;
    var bd = bmp.LockBits(new Rectangle(0, 0, W, H), System.Drawing.Imaging.ImageLockMode.ReadOnly, System.Drawing.Imaging.PixelFormat.Format24bppRgb);
    int stride = bd.Stride;
    byte[] px = new byte[stride * H];
    Marshal.Copy(bd.Scan0, px, 0, px.Length);
    bmp.UnlockBits(bd);
    int step = Math.Max(1, W / 320);
    int gw = W / step; if (gw < 4) { step = 1; gw = W; }
    int gh = H / step; if (gh < 4) { gh = H; }
    int n = gw * gh;
    float[] R = new float[n], G = new float[n], B = new float[n];
    int[] hist = new int[512];
    for (int gy = 0; gy < gh; gy++) {
      for (int gx = 0; gx < gw; gx++) {
        int x0 = gx * step, y0 = gy * step;
        int x1 = Math.Min(W - 1, x0 + step / 2), y1 = Math.Min(H - 1, y0 + step / 2);
        int o0 = y0 * stride + x0 * 3, o1 = y1 * stride + x1 * 3;
        float b = (px[o0] + px[o1]) * 0.5f, g = (px[o0 + 1] + px[o1 + 1]) * 0.5f, r = (px[o0 + 2] + px[o1 + 2]) * 0.5f;
        int i = gy * gw + gx;
        R[i] = r; G[i] = g; B[i] = b;
        hist[(((int)r >> 5) << 6) | (((int)g >> 5) << 3) | ((int)b >> 5)]++;
      }
    }
    int bi = 0;
    for (int k = 1; k < 512; k++) { if (hist[k] > hist[bi]) bi = k; }
    float bgr = ((bi >> 6) & 7) * 32f + 16f, bgg = ((bi >> 3) & 7) * 32f + 16f, bgb = (bi & 7) * 32f + 16f;
    float[] Wt = new float[n];
    for (int gy = 0; gy < gh; gy++) {
      for (int gx = 0; gx < gw; gx++) {
        int i = gy * gw + gx;
        float r = R[i], g = G[i], b = B[i];
        float dr = r - bgr, dg = g - bgg, db = b - bgb;
        float dist = (float)(Math.Sqrt(dr * dr + dg * dg + db * db) / 255.0); if (dist > 1f) dist = 1f;
        int xl = gx > 0 ? gx - 1 : gx, xr2 = gx < gw - 1 ? gx + 1 : gx;
        int yu = gy > 0 ? gy - 1 : gy, yd = gy < gh - 1 ? gy + 1 : gy;
        float lumR2 = Lum(R, G, B, gy * gw + xr2), lumL2 = Lum(R, G, B, gy * gw + xl);
        float lumU2 = Lum(R, G, B, yu * gw + gx), lumD2 = Lum(R, G, B, yd * gw + gx);
        float gxd = (lumR2 - lumL2) * 0.5f, gyd = (lumD2 - lumU2) * 0.5f;
        float grad = (float)(Math.Sqrt(gxd * gxd + gyd * gyd) / 45.0); if (grad > 1f) grad = 1f;
        float mx = Math.Max(r, Math.Max(g, b)), mn = Math.Min(r, Math.Min(g, b));
        float skin = 0f;
        if (r > 90f && g > 35f && b > 15f && r > g && r > b && (r - b) > 18f && (r - g) > 8f) {
          float sat = (mx - mn) / (mx + 1f);
          if (sat > 0.08f && sat < 0.65f) skin = 1f;
        }
        float wt = 0.55f * grad + 0.32f * dist + 0.50f * skin;
        if (wt < 0.12f) wt = 0f;
        Wt[i] = wt;
      }
    }
    int nAxis = horizontal ? gw : gh;
    double[] prof = new double[nAxis];
    for (int gy = 0; gy < gh; gy++) {
      for (int gx = 0; gx < gw; gx++) {
        int i = gy * gw + gx;
        if (horizontal) prof[gx] += Wt[i]; else prof[gy] += Wt[i];
      }
    }
    double tot = 0; for (int i = 0; i < nAxis; i++) tot += prof[i];
    int axisPx = horizontal ? W : H;
    int maxOff = axisPx - cropLen; if (maxOff < 0) maxOff = 0;
    if (maxOff == 0) { keptRatio = 1.0; return 0; }
    if (tot <= 0.0001) { keptRatio = 1.0; return maxOff / 2; }
    int rad = Math.Max(2, nAxis / 50);
    double[] sm = new double[nAxis];
    for (int i = 0; i < nAxis; i++) {
      double s = 0; int c = 0;
      for (int j = i - rad; j <= i + rad; j++) { if (j >= 0 && j < nAxis) { s += prof[j]; c++; } }
      sm[i] = s / c;
    }
    double[] pre = new double[nAxis + 1];
    for (int i = 0; i < nAxis; i++) pre[i + 1] = pre[i] + sm[i];
    double tot2 = pre[nAxis];
    int winCols = (int)Math.Round(cropLen / (double)step);
    if (winCols < 1) winCols = 1;
    if (winCols > nAxis) winCols = nAxis;
    double best = double.MinValue; int bestS = 0;
    for (int s = 0; s + winCols <= nAxis; s++) {
      int offPx = s * step;
      if (offPx > maxOff) break;
      double m = pre[s + winCols] - pre[s];
      double rel = Math.Abs(offPx - maxOff / 2.0) / (maxOff / 2.0);
      double score = m - 0.004 * (tot2 / nAxis * winCols) * rel;
      if (score > best) { best = score; bestS = s; }
    }
    int off = bestS * step; if (off > maxOff) off = maxOff;
    keptRatio = (pre[bestS + winCols] - pre[bestS]) / tot2;
    return off;
  }
}
"@ -ReferencedAssemblies System.Drawing.dll
[void][WEShotNative]::SetProcessDPIAware()
# ---------------------------------------------------------------- 收集壁纸清单
function Clean([string]$s, [int]$limit = 120) {
    if (-not $s) { return '' }
    $s = [regex]::Replace($s, '<[^>]+>', ' ')
    $s = [regex]::Replace($s, '\[/?[a-zA-Z0-9_=,# .-]+\]', ' ')
    $s = [regex]::Replace($s, 'https?://\S+', ' ')
    $s = [regex]::Replace($s, '\s+', ' ').Trim()
    if ($s.Length -gt $limit) { $s = $s.Substring(0, $limit) }
    return $s
}

$list = New-Object System.Collections.ArrayList
# ---- 读取电脑端「下载 / 订阅时间」（Steam 的 appworkshop_431960.acf 里每个工坊条目都有 timeupdated）----
$script:TimeUpdated = @{}
if (-not $AcfPath) {
    try {
        $wsParent = Split-Path (Split-Path $WorkshopDir -Parent) -Parent
        if ($wsParent) { $AcfPath = Join-Path $wsParent 'appworkshop_431960.acf' }
    } catch { $AcfPath = '' }
}
if ($AcfPath -and (Test-Path -LiteralPath $AcfPath)) {
    try {
        $acfText = Get-Content -LiteralPath $AcfPath -Raw
        foreach ($mm in [regex]::Matches($acfText, '"(\d{5,})"\s*\{\s*"size"\s*"\d+"\s*"timeupdated"\s*"(\d+)"')) {
            $script:TimeUpdated[$mm.Groups[1].Value] = [long]$mm.Groups[2].Value
        }
    } catch {}
}
# ---- 读取 Steam 的「订阅日期」（431960_subscriptions.vdf 里每个条目的 time_subscribed）----
# Wallpaper Engine「已安装」列表选「订阅日期」排序时，就是按这个时间从新到旧排；比 acf 的 timeupdated（最后一次下载/更新时间）更准。
$script:SubTime = @{}
$script:SubIndex = @{}
$vdfCands = New-Object System.Collections.ArrayList
try {
    $steamRoots = @()
    foreach ($regPath in @('HKCU:\Software\Valve\Steam', 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam')) {
        try {
            $sp = [string](Get-ItemProperty -Path $regPath -ErrorAction SilentlyContinue).SteamPath
            if ($sp) { $sp = $sp -replace '/', '\'; if ($steamRoots -notcontains $sp) { $steamRoots += $sp } }
        } catch {}
    }
    foreach ($sp in @('C:\Program Files (x86)\Steam', 'C:\Program Files\Steam', 'D:\Steam')) {
        if ($steamRoots -notcontains $sp) { $steamRoots += $sp }
    }
    foreach ($sr in $steamRoots) {
        $ud = Join-Path $sr 'userdata'
        if (Test-Path -LiteralPath $ud) {
            Get-ChildItem -LiteralPath $ud -Directory -ErrorAction SilentlyContinue | ForEach-Object {
                $vdf = Join-Path $_.FullName 'ugc\431960_subscriptions.vdf'
                if (Test-Path -LiteralPath $vdf) { [void]$vdfCands.Add($vdf) }
            }
        }
    }
} catch {}
if ($vdfCands.Count -gt 0) {
    $vdfPath = @($vdfCands | Sort-Object { (Get-Item -LiteralPath $_ -ErrorAction SilentlyContinue).Length } -Descending)[0]
    try {
        $vdfText = Get-Content -LiteralPath $vdfPath -Raw
        $subSeq = 0
        foreach ($mm in [regex]::Matches($vdfText, '"publishedfileid"\s+"(\d+)"\s*"time_subscribed"\s+"(\d+)"')) {
            $sid = $mm.Groups[1].Value
            $script:SubTime[$sid] = [long]$mm.Groups[2].Value
            $script:SubIndex[$sid] = $subSeq
            $subSeq++
        }
        Write-Output ("[convert] 订阅时间: " + $vdfPath + " （" + $script:SubTime.Count + " 条）")
    } catch {}
} else {
    Write-Output '[convert] 未找到 Steam 订阅记录（431960_subscriptions.vdf），将退回按下载时间排序'
}
function Add-Folder([string]$folder, [string]$source) {
    $pj = Join-Path $folder 'project.json'
    if (-not (Test-Path -LiteralPath $pj)) { return }
    try { $j = Get-Content -LiteralPath $pj -Raw -Encoding UTF8 | ConvertFrom-Json } catch { return }
    $type = ([string]$j.type).Trim().ToLower()
    $fileRel = ([string]$j.file).Trim().ToLower()
    $isScene = ($type -eq 'scene') -or (($type -eq '') -and $fileRel.EndsWith('.json'))
    if (-not $isScene) { return }
    $name = Split-Path -Leaf $folder
    $id = if ($source -eq 'workshop') { 'w' + $name } else { 'l' + ($name -replace '[^A-Za-z0-9_.-]', '_') }
    $title = Clean ([string]$j.title)
    if (-not $title) { $title = $name }
    $desc = Clean ([string]$j.description) 160
    $ts = 0
    $sub = 0
    $subIdx = 1000000000
    if ($source -eq 'workshop') {
        if ($script:TimeUpdated.ContainsKey($name)) { $ts = [long]$script:TimeUpdated[$name] }
        else { try { $ts = ([DateTimeOffset](Get-Item -LiteralPath $folder).LastWriteTimeUtc).ToUnixTimeSeconds() } catch { $ts = 0 } }
        if ($script:SubTime.ContainsKey($name)) {
            $sub = [long]$script:SubTime[$name]
            if ($script:SubIndex.ContainsKey($name)) { $subIdx = [int]$script:SubIndex[$name] }
        } elseif ($ts -gt 0) {
            # 已退订但文件还在（Steam 订阅列表里没有）：用 acf 的下载时间兜底
            $sub = [long]$ts
        }
    } else {
        try { $ts = ([DateTimeOffset](Get-Item -LiteralPath $pj).LastWriteTimeUtc).ToUnixTimeSeconds() } catch { $ts = 0 }
    }
    [void]$list.Add([pscustomobject]@{
        id = $id; title = $title; desc = $desc; source = $source; ts = $ts; sub = $sub; subIdx = $subIdx
        workshopID = if ($source -eq 'workshop') { $name } else { $null }
        folder = $folder; pj = $pj
    })
}

if ($WorkshopDir -and (Test-Path -LiteralPath $WorkshopDir)) {
    Get-ChildItem -LiteralPath $WorkshopDir -Directory | Sort-Object Name | ForEach-Object { Add-Folder $_.FullName 'workshop' }
}
$localSubs = @('myprojects')
if ($IncludeBuiltin) { $localSubs += 'defaultprojects' }
foreach ($sub in $localSubs) {
    $d = Join-Path $WEDir "projects\$sub"
    if (Test-Path -LiteralPath $d) {
        Get-ChildItem -LiteralPath $d -Directory | Sort-Object Name | ForEach-Object { Add-Folder $_.FullName 'local' }
    }
}
if ($Only) { $list = @($list | Where-Object { $_.workshopID -eq $Only -or $_.id -eq $Only }) }
# 排序：按电脑端 Wallpaper Engine 的「订阅日期」从新到旧（同一秒再按订阅文件里的先后、最后按标题）
$list = @($list | Sort-Object @{ Expression = { [long]$_.sub }; Descending = $true }, @{ Expression = { [int]$_.subIdx } }, @{ Expression = { $_.title.ToLower() } })
if ($Limit -gt 0 -and $list.Count -gt $Limit) { $list = $list[0..($Limit - 1)] }

# -PlanOnly：只扫描电脑端 Wallpaper Engine 壁纸库并把清单写到 JSON（不打开预览窗口、不渲染），
# 供 USB 同步程序先读取 iPad 壁纸库、对比后再决定真正需要转换哪些壁纸。
if ($PlanOnly) {
    $planItems = @($list | ForEach-Object { [ordered]@{ id = $_.id; title = $_.title; desc = $_.desc; workshopID = $_.workshopID; source = $_.source; sub = $_.sub; ts = $_.ts } })
    if ($PlanJson) {
        [IO.File]::WriteAllText($PlanJson, (ConvertTo-Json -InputObject $planItems -Depth 4), (New-Object System.Text.UTF8Encoding($false)))
    }
    Write-Output ("[convert] 扫描电脑壁纸库完成: " + $list.Count + " 张")
    if ($script:ConvertMutex) { try { $script:ConvertMutex.ReleaseMutex() } catch {} }
    exit 0
}

# -NeedIds / -NeedIdsFile：只渲染指定的缺失壁纸；清单仍然按完整电脑壁纸库重写
$needSet = $null
if ($NeedIds -or $NeedIdsFile) {
    $rawIds = ''
    if ($NeedIdsFile -and (Test-Path -LiteralPath $NeedIdsFile)) { $rawIds += ' ' + (Get-Content -LiteralPath $NeedIdsFile -Raw -Encoding UTF8) }
    if ($NeedIds) { $rawIds += ' ' + $NeedIds }
    $needSet = @{}
    foreach ($tok in ($rawIds -split '[,\s]+')) { $t = $tok.Trim(); if ($t) { $needSet[$t] = $true } }
}
$targetList = @(if ($needSet) { $list | Where-Object { $needSet.ContainsKey($_.id) } } else { $list })

# ---------------------------------------------------------------- RePKG：读壁纸的设计比例
$script:RepkgLauncher = Join-Path $RepkgDir 'repkg-launch.dll'
$script:RepkgRuntime = Join-Path $RepkgDir 'repkg-launch.runtimeconfig.json'
$script:Dotnet = ''
if ($DotnetExe -and (Test-Path -LiteralPath $DotnetExe)) { $script:Dotnet = $DotnetExe }
if (-not $script:Dotnet -and (Test-Path -LiteralPath 'C:\Program Files\dotnet\dotnet.exe')) { $script:Dotnet = 'C:\Program Files\dotnet\dotnet.exe' }
if (-not $script:Dotnet) { $c = Get-Command dotnet.exe -ErrorAction SilentlyContinue; if ($c) { $script:Dotnet = $c.Source } }
$script:RepkgOk = (Test-Path -LiteralPath $script:RepkgLauncher) -and (Test-Path -LiteralPath $script:RepkgRuntime) -and ($script:Dotnet -ne '')
$script:RepkgCache = Join-Path $env:LOCALAPPDATA 'iPadWallpaperTools\scenejson'
# 去时钟副本的缓存目录：必须放在纯英文路径（部分系统环境下带中文的用户目录可能导致 WE 读取失败）
$script:NoClockCache = Join-Path $env:PUBLIC 'iPadWallpaperTools\noclock'
if (-not $env:PUBLIC) { $script:NoClockCache = 'C:\Users\Public\iPadWallpaperTools\noclock' }
if (-not $script:RepkgOk) { Write-Output '[repkg] 未找到 RePKG 解包组件（repkg_cli）或 dotnet，将按默认 16:9 比例渲染' }
# 识别「时间 / 日期」文字图层：脚本里用到当前日期时间（new Date(...) / getHours 等），或者名字就叫 Time/Date/Clock/时间/日期… 且带脚本
$script:ClockRegex = 'new Date\s*\(|Date\.now|\bgetHours\b|\bgetMinutes\b|\bgetSeconds\b|\bgetUTCHours\b|\bgetUTCMinutes\b|\bgetUTCDate\b|\bgetUTCMonth\b|\bgetUTCFullYear\b|\bgetFullYear\b|\bgetMonth\s*\(|\bgetDate\s*\(|\bgetDay\s*\(|toLocaleTimeString|toLocaleDateString|toTimeString|toDateString|toLocaleString\s*\(|Intl\.DateTimeFormat'
$script:ClockNameRegex = '^(time|date|clock|day|week|weekday|hour|minute|second|seconds|timer|时间|日期|星期|时钟|秒钟|时段|日历)$'

function Test-ClockTextObject($o) {
    if (-not $o.text) { return $false }
    $sc = [string]$o.text.script
    if (-not $sc) { return $false }
    if ($sc -match $script:ClockRegex) { return $true }
    $nm = ([string]$o.name).Trim()
    if ($nm -and ($nm -match $script:ClockNameRegex)) { return $true }
    return $false
}

# 给带「时间 / 日期」文字的壁纸做一份去掉时钟图层的副本（解包到缓存目录里改，不动电脑里的原壁纸），
# 返回可直接交给 Wallpaper Engine 渲染的 project.json 路径；没有时间文字、或做不了时返回 ''（按原壁纸直接渲染）。
function Get-NoClockProject($it) {
    $sf = Get-SceneFile $it
    if (-not $sf) { return '' }
    $sj = $null
    try { $sj = Get-Content -LiteralPath $sf -Raw -Encoding UTF8 | ConvertFrom-Json } catch { return '' }
    $timeObjs = @(@($sj.objects) | Where-Object { Test-ClockTextObject $_ })
    if ($timeObjs.Count -le 0) { return '' }

    $dst = Join-Path $script:NoClockCache $it.id
    $pjOut = Join-Path $dst 'project.json'
    $sjOut = Join-Path $dst 'scene.json'
    $marker = Join-Path $dst '.noclock'
    $srcPj = $it.pj
    $fileRel = ''
    try { $pjj = Get-Content -LiteralPath $srcPj -Raw -Encoding UTF8 | ConvertFrom-Json; $fileRel = [string]$pjj.file } catch { $fileRel = '' }
    $srcPkg = ''
    if ($fileRel -match '\.pkg$') { $srcPkg = Join-Path $it.folder $fileRel }
    if ((-not $srcPkg) -or (-not (Test-Path -LiteralPath $srcPkg))) { $srcPkg = Join-Path $it.folder 'scene.pkg' }
    if (-not (Test-Path -LiteralPath $srcPkg)) { $srcPkg = '' }
    $stamp = '0'
    try {
        if ($srcPkg) { $stamp = [string](Get-Item -LiteralPath $srcPkg).LastWriteTimeUtc.Ticks }
        else { $stamp = [string](Get-Item -LiteralPath $srcPj).LastWriteTimeUtc.Ticks }
    } catch {}

    $needBuild = $true
    if ((Test-Path -LiteralPath $marker) -and (Test-Path -LiteralPath $pjOut) -and (Test-Path -LiteralPath $sjOut)) {
        try { if (((Get-Content -LiteralPath $marker -Raw).Trim()) -eq $stamp) { $needBuild = $false } } catch {}
    }
    if ($needBuild) {
        if (Test-Path -LiteralPath $dst) { Remove-Item -LiteralPath $dst -Recurse -Force -ErrorAction SilentlyContinue }
        New-Item -ItemType Directory -Path $dst -Force | Out-Null
        if ($srcPkg) {
            if (-not $script:RepkgOk) { return '' }
            # --no-tex-convert：贴图保持 .tex 原样（Wallpaper Engine 自己就能读）；RePKG 转图片会在某些多帧贴图上崩溃
            # 另外 PS 5.1 在 ErrorActionPreference=Stop 时会把外部程序写到 stderr 的报错当成异常，这里临时放宽
            $oldEap = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
            try { & $script:Dotnet exec --runtimeconfig $script:RepkgRuntime $script:RepkgLauncher extract -o $dst -c --no-tex-convert $srcPkg 2>$null | Out-Null } finally { $ErrorActionPreference = $oldEap }
        } else {
            Copy-Item -Path (Join-Path $it.folder '*') -Destination $dst -Recurse -Force -ErrorAction SilentlyContinue
        }
        if (-not (Test-Path -LiteralPath $sjOut)) { return '' }
        if (-not (Test-Path -LiteralPath $pjOut)) {
            try { Copy-Item -LiteralPath $srcPj -Destination $pjOut -Force } catch { return '' }
        }
        # 1) 从 scene.json 的 objects 里删掉时间 / 日期文字图层；记下控制它们显示的项目属性名
        $editOk = $false; $userProps = @()
        try {
            $s2 = Get-Content -LiteralPath $sjOut -Raw -Encoding UTF8 | ConvertFrom-Json
            $keep = @(); $n = 0
            foreach ($o in @($s2.objects)) {
                if (Test-ClockTextObject $o) {
                    $n++
                    if ($o.visible -and $o.visible.user) { $userProps += [string]$o.visible.user }
                } else { $keep += $o }
            }
            if (($n -gt 0) -and ($keep.Count -gt 0)) {
                $s2.objects = @($keep)
                [IO.File]::WriteAllText($sjOut, (ConvertTo-Json -InputObject $s2 -Depth 40), (New-Object System.Text.UTF8Encoding($false)))
                $editOk = $true
            }
        } catch { $editOk = $false }
        if (-not $editOk) { return '' }
        # 2) project.json 里把「时间 / 日期」的显示开关设成 false，并确保 file 指向改好的 scene.json
        try {
            $p2 = Get-Content -LiteralPath $pjOut -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($p2.general -and $p2.general.properties) {
                foreach ($pp in $p2.general.properties.PSObject.Properties) {
                    if (($userProps -contains $pp.Name) -and ([string]$pp.Value.type -eq 'bool')) { $pp.Value.value = $false }
                }
            }
            $p2.file = 'scene.json'
            [IO.File]::WriteAllText($pjOut, (ConvertTo-Json -InputObject $p2 -Depth 40), (New-Object System.Text.UTF8Encoding($false)))
        } catch {}
        [IO.File]::WriteAllText($marker, $stamp, (New-Object System.Text.UTF8Encoding($false)))
    }
    if (Test-Path -LiteralPath $pjOut) { return $pjOut }
    return ''
}

function Get-SceneFile($it) {
    $fileRel = ''
    try { $j = Get-Content -LiteralPath $it.pj -Raw -Encoding UTF8 | ConvertFrom-Json; $fileRel = [string]$j.file } catch { $fileRel = '' }
    if ($fileRel -and ($fileRel -notmatch '\.pkg$')) {
        $p = Join-Path $it.folder $fileRel
        if (Test-Path -LiteralPath $p) { return $p }
    }
    $p2 = Join-Path $it.folder 'scene.json'
    if (Test-Path -LiteralPath $p2) { return $p2 }
    $cacheDir = Join-Path $script:RepkgCache $it.id
    $cacheJson = Join-Path $cacheDir 'scene.json'
    if (Test-Path -LiteralPath $cacheJson) { return $cacheJson }
    if (-not $script:RepkgOk) { return '' }
    $pkg = ''
    if ($fileRel -match '\.pkg$') { $pkg = Join-Path $it.folder $fileRel }
    if ((-not $pkg) -or (-not (Test-Path -LiteralPath $pkg))) { $pkg = Join-Path $it.folder 'scene.pkg' }
    if (-not (Test-Path -LiteralPath $pkg)) { return '' }
    New-Item -ItemType Directory -Path $cacheDir -Force | Out-Null
    & $script:Dotnet exec --runtimeconfig $script:RepkgRuntime $script:RepkgLauncher extract -o $cacheDir -e json $pkg 2>$null | Out-Null
    if (Test-Path -LiteralPath $cacheJson) { return $cacheJson }
    return ''
}

function Get-DesignAspect($it) {
    $aspect = 0.0; $desc = ''
    $sf = Get-SceneFile $it
    if ($sf) {
        try {
            $sj = Get-Content -LiteralPath $sf -Raw -Encoding UTF8 | ConvertFrom-Json
            $op = $sj.general.orthogonalprojection
            if ($op -and ([double]$op.width -gt 0) -and ([double]$op.height -gt 0)) {
                $aspect = [double]$op.width / [double]$op.height
                $desc = ('ortho ' + [int]$op.width + 'x' + [int]$op.height)
            }
        } catch { $aspect = 0.0 }
    }
    if (($aspect -lt 0.9) -or ($aspect -gt 6.0)) {
        $aspect = 16.0 / 9.0
        if (-not $desc) { $desc = 'default 16:9' }
    }
    return [pscustomobject]@{ Aspect = $aspect; Desc = $desc }
}

function Get-RenderWindow([double]$aspect) {
    # 返回 Wallpaper Engine 窗口“外框”应有的像素尺寸（按设计比例，不超过最大外框）
    if ($aspect -le 0) { $aspect = 16.0 / 9.0 }
    $maxA = [double]$script:MaxOuterW / [double]$script:MaxOuterH
    if ($aspect -ge $maxA) {
        $w = $script:MaxOuterW; $h = [int][Math]::Round($script:MaxOuterW / $aspect)
        if ($h -gt $script:MaxOuterH) { $h = $script:MaxOuterH }
    } else {
        $h = $script:MaxOuterH; $w = [int][Math]::Round($script:MaxOuterH * $aspect)
        if ($w -gt $script:MaxOuterW) { $w = $script:MaxOuterW }
    }
    if ($w -lt 64) { $w = 64 }
    if ($h -lt 64) { $h = 64 }
    return @($w, $h)
}

function Get-RequestWindow([double]$aspect) {
    # Wallpaper Engine 会给窗口额外加一圈隐形边框（本机实测 18x47，随缩放比例变），请求尺寸要先减掉这圈补偿
    $o = Get-RenderWindow $aspect
    $rw = $o[0] - $script:ChromeX; $rh = $o[1] - $script:ChromeY
    if ($rw -lt 32) { $rw = 32 }
    if ($rh -lt 32) { $rh = 32 }
    return @($rw, $rh)
}

Write-Output ("[convert] 本次目标: " + $targetList.Count + " 张（电脑壁纸库共 " + $list.Count + " 张）")

# ---------------------------------------------------------------- 截图工具
$WIN = 'WEShot'
$script:WERestartTried = $false

function Restart-WallpaperEngine {
    Write-Output '[convert] 检测到 Wallpaper Engine 当前实例无法响应渲染请求（常见于 Steam 以管理员方式开着），正在自动重启后继续…'
    try {
        Get-Process wallpaper64, wallpaperui, wallpaper32 -ErrorAction SilentlyContinue | ForEach-Object {
            try { Stop-Process -Id $_.Id -Force -ErrorAction Stop } catch {}
        }
    } catch {}
    Start-Sleep -Milliseconds 800
}

function Close-Popup {
    # 没有 WEShot 窗口时不要发 closeWallpaper：否则 Wallpaper Engine 会被意外拉起一个主进程留在后台
    if ([WEShotNative]::Find($WIN) -eq [IntPtr]::Zero) { return }
    Start-Process -FilePath $WE64 -ArgumentList "-control closeWallpaper -location $WIN" -WindowStyle Hidden | Out-Null
    for ($i = 0; $i -lt 20; $i++) {
        Start-Sleep -Milliseconds 150
        if ([WEShotNative]::Find($WIN) -eq [IntPtr]::Zero) { break }
    }
}

function Start-WEShotWindow([string]$pjPath, [int]$winW, [int]$winH, [int]$waitLoops) {
    $cliArgs = '-control openWallpaper -file "' + $pjPath + '" -playInWindow ' + $WIN + ' -width ' + $winW + ' -height ' + $winH + ' -x 0 -y 0 -borderless -activate'
    Start-Process -FilePath $WE64 -ArgumentList $cliArgs -WindowStyle Hidden | Out-Null
    for ($i = 0; $i -lt $waitLoops; $i++) {
        Start-Sleep -Milliseconds 150
        $h = [WEShotNative]::Find($WIN)
        if ($h -ne [IntPtr]::Zero) { return $h }
    }
    return [IntPtr]::Zero
}

function Capture-Wallpaper($it, [string]$pjPath, [int]$winW, [int]$winH, [string]$outPath, [string]$thumbPath) {
    Close-Popup
    $hwnd = Start-WEShotWindow $pjPath $winW $winH 40
    if ($hwnd -eq [IntPtr]::Zero -and (-not $script:WERestartTried)) {
        $script:WERestartTried = $true
        Restart-WallpaperEngine
        Close-Popup
        $hwnd = Start-WEShotWindow $pjPath $winW $winH 60
    }
    if ($hwnd -eq [IntPtr]::Zero) { $script:CaptureErr = 'no-window'; return $null }
    Start-Sleep -Milliseconds $SettleMs
    $rendered = $false; $bmp = $null; $lastOk = $false; $w = 0; $h = 0
    for ($attempt = 0; $attempt -lt 5; $attempt++) {
        if ($attempt -gt 0) {
            if ($bmp) { $bmp.Dispose(); $bmp = $null }
            Start-Sleep -Milliseconds 500
        }
        $w = 0; $h = 0
        if (-not [WEShotNative]::Rect($hwnd, [ref]$w, [ref]$h)) { continue }
        $bmp = New-Object System.Drawing.Bitmap $w, $h, ([System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $hdc = $g.GetHdc()
        $lastOk = [WEShotNative]::PrintWindow($hwnd, $hdc, 2)
        $g.ReleaseHdc($hdc); $g.Dispose()
        if ($lastOk -and [WEShotImg]::LooksRendered($bmp)) { $rendered = $true; break }
    }
    if (-not $rendered) {
        $script:CaptureErr = ('not-rendered ok=' + $lastOk + ' size=' + $w + 'x' + $h)
        if ($bmp) { $bmp.Dispose() }
        return $null
    }
    # ----- 按显著性把母版裁成 iPad 10 比例（2360:1640）-----
    $tAspect = [double]$Width / [double]$Height
    $aAspect = [double]$bmp.Width / [double]$bmp.Height
    $cx = 0; $cy = 0; $cw = $bmp.Width; $ch = $bmp.Height; $kept = 1.0; $mode = 'full'
    if ($aAspect -gt ($tAspect * 1.003)) {
        $ch = $bmp.Height; $cw = [int][Math]::Round($ch * $tAspect)
        if ($cw -gt $bmp.Width) { $cw = $bmp.Width }
        $kept = 0.0
        $cx = [WEShotImg]::BestOffset($bmp, $cw, $true, [ref]$kept)
        $cy = 0; $mode = 'h'
    } elseif ($aAspect -lt ($tAspect / 1.003)) {
        $cw = $bmp.Width; $ch = [int][Math]::Round($cw / $tAspect)
        if ($ch -gt $bmp.Height) { $ch = $bmp.Height }
        $kept = 0.0
        $cy = [WEShotImg]::BestOffset($bmp, $ch, $false, [ref]$kept)
        $cx = 0; $mode = 'v'
    }
    $res = [WEShotImg]::CropResizeSave($bmp, $cx, $cy, $cw, $ch, $Width, $Height, $Quality, $outPath, $thumbPath, $ThumbW)
    $bmp.Dispose()
    if (-not $res) { $script:CaptureErr = 'crop-resize-failed'; return $null }
    return [pscustomobject]@{ Kept = [Math]::Round($kept, 3); Mode = $mode; Cx = $cx; Cy = $cy; Cw = $cw; Ch = $ch; Mw = $w; Mh = $h }
}

# ---------------------------------------------------------------- 校准窗口边框补偿
$script:ChromeX = 18; $script:ChromeY = 47
$script:MaxOuterW = $MaxWinW; $script:MaxOuterH = $MaxWinH
function Open-ProbeWindow([string]$pj, [int]$rw, [int]$rh) {
    Close-Popup
    $hwnd = Start-WEShotWindow $pj $rw $rh 35
    if ($hwnd -eq [IntPtr]::Zero) { return @(0, 0) }
    $w = 0; $h = 0
    [void][WEShotNative]::Rect($hwnd, [ref]$w, [ref]$h)
    return @($w, $h)
}
function Initialize-WindowCalibration($probe) {
    # 第一次探测先不重启：如果已有 Wallpaper Engine 能正常响应就直接用；
    # 如果不能创建 WEShot（常见于 Steam / WE 以管理员方式运行，普通权限的 -control 无法控制它），
    # 自动结束旧实例后重新启动一个受控实例再试。
    $a = Open-ProbeWindow $probe.pj 1200 675
    if ($a[0] -le 0) {
        Restart-WallpaperEngine
        $script:WERestartTried = $true
        $a = Open-ProbeWindow $probe.pj 1200 675
    }
    $ok = $false
    if ($a[0] -gt 0) {
        $ok = $true
        $dx = $a[0] - 1200; $dy = $a[1] - 675
        if (($dx -ge 0) -and ($dx -le 80)) { $script:ChromeX = $dx }
        if (($dy -ge 0) -and ($dy -le 120)) { $script:ChromeY = $dy }
        $b = Open-ProbeWindow $probe.pj ($script:MaxOuterW - $script:ChromeX) ($script:MaxOuterH - $script:ChromeY)
        if (($b[0] -ge 640) -and ($b[1] -ge 360)) { $script:MaxOuterW = $b[0]; $script:MaxOuterH = $b[1] }
        Write-Output ("[convert] 窗口校准: 边框补偿 " + $script:ChromeX + "x" + $script:ChromeY + "，最大外框 " + $script:MaxOuterW + "x" + $script:MaxOuterH)
    } else {
        Write-Output '[convert] 警告：仍然打不开 Wallpaper Engine 预览窗口。'
    }
    Close-Popup
    return $ok
}

# ---------------------------------------------------------------- 主循环
$manifestPath = Join-Path $OutDir 'manifest.json'
$cropPath = Join-Path $OutDir 'cropinfo.json'
$cropInfo = @{}
if (Test-Path -LiteralPath $cropPath) {
    try {
        $old = Get-Content -LiteralPath $cropPath -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($o in $old) { $cropInfo[$o.id] = $o }
    } catch {}
}
$done = 0; $fail = New-Object System.Collections.ArrayList; $index = 0
$needTargets = @($targetList | Where-Object {
    $ip = Join-Path $imgDir ($_.id + '.jpg'); $tp = Join-Path $thumbDir ($_.id + '.jpg')
    $Force -or (-not (Test-Path -LiteralPath $ip)) -or (-not (Test-Path -LiteralPath $tp)) -or ((Get-Item -LiteralPath $ip).Length -lt 12000)
})
$script:RenderBlocked = $false
if ($needTargets.Count -gt 0) {
    $calibOk = Initialize-WindowCalibration $needTargets[0]
    if (-not $calibOk) {
        $script:RenderBlocked = $true
        Write-Output '[convert] 无法打开 Wallpaper Engine 预览窗口（可能正被更高权限的实例占用或卡死）。本次跳过渲染，已有壁纸不受影响；请先退出 Wallpaper Engine（托盘右键退出）或重启电脑后再试。'
    }
} else {
    Write-Output '[convert] 目标中没有需要渲染的新图，跳过窗口校准'
}

foreach ($it in $targetList) {
    $index++
    $fileName = $it.id + '.jpg'
    $outPath = Join-Path $imgDir $fileName
    $thumbPath = Join-Path $thumbDir $fileName
    $need = $Force -or (-not (Test-Path -LiteralPath $outPath)) -or (-not (Test-Path -LiteralPath $thumbPath)) -or ((Get-Item -LiteralPath $outPath).Length -lt 12000)
    $note = ''
    $usedNoClock = $false
    $ok = $false
    if ($need -and $script:RenderBlocked) {
        $script:CaptureErr = 'render-unavailable'
        [void]$fail.Add($it.id + ' ' + $it.title)
        Write-Output ("[convert] ($index/$($targetList.Count)) FAIL  $($it.id) $($it.title) | 已跳过渲染（预览窗口不可用）")
        continue
    }
    if ($need) {
        $da = Get-DesignAspect $it
        $reqWin = Get-RequestWindow $da.Aspect
        $pjRender = $it.pj
        try { $pjNoClock = Get-NoClockProject $it } catch { $pjNoClock = ''; Write-Output ('[convert] 去时钟副本失败 ' + $it.id + ': ' + $_.Exception.Message) }
        if ($pjNoClock) { $pjRender = $pjNoClock; $usedNoClock = $true }
        $info = $null
        for ($try = 1; $try -le 2 -and -not $ok; $try++) {
            try { $info = Capture-Wallpaper $it $pjRender $reqWin[0] $reqWin[1] $outPath $thumbPath; $ok = ($null -ne $info) } catch { $ok = $false; $info = $null; Write-Output ('[convert] 异常 ' + $it.id + ': ' + $_.Exception.Message) }
            if (-not $ok) {
                if ($script:CaptureErr -eq 'no-window' -and $script:WERestartTried) {
                    $script:RenderBlocked = $true
                    Write-Output '[convert] 连续无法创建渲染窗口，停止继续尝试并跳过剩余渲染（已有壁纸不受影响）。'
                    break
                }
                Start-Sleep -Milliseconds 800
            }
        }
        if ((-not $ok) -and (-not $script:RenderBlocked) -and ($pjRender -ne $it.pj)) {
            Write-Output ('[convert] 去时钟副本渲染失败，退回原壁纸: ' + $it.id + ' (' + $script:CaptureErr + ')')
            try { $info = Capture-Wallpaper $it $it.pj $reqWin[0] $reqWin[1] $outPath $thumbPath; $ok = ($null -ne $info) } catch { $ok = $false; $info = $null }
            if ($ok) { $usedNoClock = $false }
        }
        if ($ok) {
            $cropInfo[$it.id] = [ordered]@{ id = $it.id; kept = $info.Kept; mode = $info.Mode; cx = $info.Cx; cy = $info.Cy; cw = $info.Cw; ch = $info.Ch; mw = $info.Mw; mh = $info.Mh; aspect = [Math]::Round($da.Aspect, 4); design = $da.Desc; noclock = $usedNoClock }
            $note = ' | design=' + [Math]::Round($da.Aspect, 3) + ' (' + $da.Desc + ') master=' + $info.Mw + 'x' + $info.Mh + ' crop=' + $info.Mode + ' kept=' + $info.Kept + $(if ($usedNoClock) { ' no-clock' } else { '' })
        } else {
            Write-Output ('[convert] 失败细节 ' + $it.id + ': ' + $script:CaptureErr)
            [void]$fail.Add($it.id + ' ' + $it.title)
        }
    }
    if (Test-Path -LiteralPath $outPath) { $done++ }
    Write-Output ("[convert] ($index/$($targetList.Count)) " + $(if ($ok -or -not $need) { 'OK ' } else { 'FAIL' }) + ' ' + $it.id + ' ' + $it.title + $note)
}
Close-Popup

# ---------------------------------------------------------------- 写清单（全量：按订阅日期从新到旧；局部 -Only/-Limit：保留其它条目只替换本次转到的）
$entries = New-Object System.Collections.ArrayList
foreach ($it in $list) {
    $fileName = $it.id + '.jpg'
    $e = [ordered]@{
        id = $it.id; title = $it.title; kind = 'image'; path = ('images/' + $fileName)
        width = $Width; height = $Height; ts = $it.ts
    }
    if ($it.sub -gt 0) { $e.sub = $it.sub }
    if ($it.workshopID) { $e.workshopID = $it.workshopID }
    if ($it.desc) { $e.desc = $it.desc }
    [void]$entries.Add($e)
}
$finalEntries = @($entries)
$fullRun = ((-not $Only) -and ($Limit -le 0))
if (-not $fullRun) {
    $oldMap = [ordered]@{}
    if (Test-Path -LiteralPath $manifestPath) {
        try {
            $old = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($o in @($old)) { $oldMap[[string]$o.id] = $o }
        } catch {}
    }
    $newMap = @{}
    foreach ($e in $entries) { $newMap[[string]$e.id] = $e }
    $merged = New-Object System.Collections.ArrayList
    foreach ($k in @($oldMap.Keys)) {
        if ($newMap.ContainsKey([string]$k)) { [void]$merged.Add($newMap[[string]$k]) } else { [void]$merged.Add($oldMap[$k]) }
    }
    foreach ($e in $entries) { if (-not $oldMap.Contains([string]$e.id)) { [void]$merged.Add($e) } }
    $finalEntries = @($merged | Sort-Object @{ Expression = { if ($null -ne $_.PSObject.Properties['sub'] -and [long]$_.sub -gt 0) { [long]$_.sub } elseif ($null -ne $_.PSObject.Properties['ts']) { [long]$_.ts } else { 0 } }; Descending = $true }, @{ Expression = { ([string]$_.title).ToLower() } })
}
$json = ConvertTo-Json -InputObject @($finalEntries) -Depth 4
Write-Output ("manifestPath=[" + $manifestPath + "] OutDir=[" + $OutDir + "] jsonLen=" + ([string]$json).Length)
[IO.File]::WriteAllText($manifestPath, $json, (New-Object System.Text.UTF8Encoding($false)))
$validIds = @{}
foreach ($e in $finalEntries) { $validIds[[string]$e.id] = $true }
if ($fullRun) {
    $removed = 0
    foreach ($dirPair in @(@($imgDir), @($thumbDir))) {
        $d0 = $dirPair[0]
        if (Test-Path -LiteralPath $d0) {
            Get-ChildItem -LiteralPath $d0 -File | Where-Object { $_.Extension.ToLower() -eq '.jpg' -and (-not $validIds.ContainsKey($_.BaseName)) } | ForEach-Object {
                Remove-Item -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue
                $removed++
            }
        }
    }
    Write-Output ("[convert] 清理不在清单里的旧文件: $removed 个")
}
$cropArr = @($cropInfo.Values | Where-Object { $validIds.ContainsKey([string]$_.id) } | Sort-Object { $_.id })
try { [IO.File]::WriteAllText($cropPath, (ConvertTo-Json -InputObject $cropArr -Depth 4), (New-Object System.Text.UTF8Encoding($false))) } catch {}
Write-Output ("[convert] 完成: 成功 $done / 目标 " + $targetList.Count + " 张；电脑壁纸库共 " + $list.Count + " 张；清单: " + $manifestPath)
if ($fail.Count -gt 0) { Write-Output ("[convert] 失败: " + ($fail -join ' ; ')) }
if ($script:ConvertMutex) { try { $script:ConvertMutex.ReleaseMutex() } catch {} }
