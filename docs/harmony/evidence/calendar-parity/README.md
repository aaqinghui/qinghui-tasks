# HarmonyOS 日历对齐证据

## 视口与数据

- HarmonyOS 设备：`127.0.0.1:15556`
- Android 参考设备：`emulator-5556`
- 物理截图：`1170×2532`
- density：`480`
- 逻辑视口：`390×844vp`
- fixture：`design/parity/fixtures.json` 的 `calendar` 集合

## 文件

- `android-*-390.png`：Android 同数据参考图。
- `harmony-*-390.png` 或 `*-390.png`：HarmonyOS 归一化截图。
- `side-by-side/*-compare.png`：左 Android、右 HarmonyOS 并排图。
- `verification.json`：截图 SHA-256、量测、检查项和残余差异。

## 覆盖状态

- 日程月历：浅色、深色、200% 字体。
- 当天任务展开：浅色、深色、200% 字体。
- 更多菜单：浅色、200% 字体。
- 简约月历、列表、日、3日、周网格、周列表、年视图和筛选条：浅色。

## 量测

以 `1170×2532 / 480dpi` 的 UI 树边界换算，标准字号下：

- 状态栏安全区：`39vp`
- 页头：`65vp`，下边界位于屏幕顶部 `104vp`
- 筛选条：`58vp`
- 月历主体：从 `162vp` 到 `751.3vp`，高 `589.3vp`

最大字号下：

- 页头：`105vp`，下边界位于屏幕顶部 `144vp`
- 筛选条：`58vp`
- 月历主体：从 `202vp` 到 `751.3vp`，高 `549.3vp`

HarmonyOS API 26 的系统字体上限为 `1.45` 倍，Android 验收图使用 `2.0` 倍；
两端都切换为紧凑大字号页头，但文字实际放大比例存在平台差异。

分类筛选在 HarmonyOS 按名称排序，Android 保留来源数据排列顺序。

## 复现

```bash
cd harmony
export QH_HDC_TARGET=127.0.0.1:15556
python3 scripts/verify-calendar-parity.py
```

完整自动采集脚本见 `scripts/capture-calendar-parity-evidence.py`。脚本对 hdc
子进程使用短超时和有限重试，并在单步失败时记录错误后继续。
