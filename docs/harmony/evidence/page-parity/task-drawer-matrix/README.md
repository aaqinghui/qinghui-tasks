# M14 任务页、抽屉与矩阵并排证据

## 设备与视口

- Android：`emulator-5556`
- HarmonyOS：`127.0.0.1:15556`
- 物理尺寸：`1170×2532`
- density：`480`
- 逻辑视口：`390×844vp`
- 固定数据：`design/parity/fixtures.json`

## 状态与文件

覆盖 `light`、`dark`、`font200` 三种状态，以及 `today`、`drawer`、`inbox`、
`matrix`、`upcoming` 五个页面。

- `android-<screen>-<state>.png`：Android 原始截图
- `harmony-<screen>-<state>.png`：HarmonyOS 原始截图
- `*-390.png`：390×844 归一化图
- `compare-<screen>-<state>-390.png`：Android/HarmonyOS 并排图

`verification.json` 记录全部截图的 SHA-256、关键边界量测、检查项和残余差异。
`behavior-verification.json` 是设备交互原始报告，主报告会汇总其最终状态。

## 量测口径

- `header_bottom_vp`：页头 Surface 第一行画布色的 y 坐标；
- `first_card_top_vp`：今天/收集箱/未来 7 天为第一张区段卡顶边；
  矩阵为第一象限顶边；
- `header_to_card_gap_vp`：上述两项之差；
- `bottom_bar_top_vp`：底栏白色 Surface 顶边；
- `fab_bbox_vp`：主色圆形 FAB 的像素包围盒，并计算右间距和与底栏上缘的间距；
- `drawer_width_vp`：抽屉白色 Surface 与遮罩的分界 x 坐标；
- 抽屉不参与页头和底栏量测，相关字段显式为 `null`。

## 复现

```bash
cd harmony
python3 scripts/capture-page-parity-evidence.py --state light
python3 scripts/capture-page-parity-evidence.py --state dark
python3 scripts/capture-page-parity-evidence.py --state font200
python3 scripts/capture-page-parity-evidence.py --verify-only
python3 scripts/verify-page-parity-behavior.py --skip-font
python3 scripts/verify-page-parity-behavior.py --font-only
```

采集脚本会校验 Android 前台窗口和目标文案；单张失败写入 `failures` 并继续，
不写假图。行为脚本每步落盘，支持分段重跑。

## 已知平台差异

- Android 状态栏约 48vp，HarmonyOS 约 39vp；
- HarmonyOS API 26 最大有效字体缩放约 1.45，Android 为 2.0；
- HarmonyOS 本地项目模型没有 color 字段，抽屉项目点使用主色；
- 中文字体栅格化、系统状态栏图标和导航栏 inset 保留平台差异；
- 真机未复验。
