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
- 当天任务展开：浅色、深色。
- 更多菜单：浅色、200% 字体。
- 简约月历、列表、日、3日、周网格、周列表、年视图和筛选条：浅色。

## 复现

```bash
cd harmony
export QH_HDC_TARGET=127.0.0.1:15556
python3 scripts/verify-calendar-parity.py
```

完整自动采集脚本见 `scripts/capture-calendar-parity-evidence.py`。脚本对 hdc
子进程使用短超时和有限重试，并在单步失败时记录错误后继续。
