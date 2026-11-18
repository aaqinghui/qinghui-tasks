# 设置、任务编辑器与快速录入并排验收

本目录以 Android 1.2.0 页面金标为唯一布局基准，保存 390×844 的
Android / HarmonyOS 并排图。原始图均为 1170×2532、480dpi。

## 覆盖状态

- `light`：浅色、标准字号。
- `dark`：深色、标准字号。
- `font200`：Android 系统字体 2.0；HarmonyOS 系统字体滑杆最大值
  `5.000000`（平台上报 1.45 倍，应用配置上限 2.0）。

`quick-add-font200.png` 和 `task-editor-font200.png` 直接复用
`docs/android/evidence/pages/` 中的项目金标，避免现场重抓被 IME 或 HDC 状态污染。
其余 Android 图由 `emulator-5556` 现场生成，HarmonyOS 图由
`127.0.0.1:15556` 现场生成。

## 页面文件

每个状态包含：

- `android-{screen}-{state}.png`
- `android-{screen}-{state}-390.png`
- `harmony-{screen}-{state}.png`
- `harmony-{screen}-{state}-390.png`
- `compare-{screen}-{state}-390.png`

`screen` 为 `settings`、`editor`、`quick-add`。浅色额外保存设置页底部、
同步与备份、外部日历，以及带 IME 的快速录入图。

## 快速录入 chip 分组

标准字号严格固定为两行，与 Android 一致：

1. 日期、优先级、标签。
2. 分类、清单、时间。

行距、列距为 `8vp`；chip 内边距 `12vp`、内部间距 `5vp`、图标 `16vp`。
最大字号时切回可换行 Flex，与 Android 大字号的多行 chip 行为一致。

## 量测摘要

单位为 vp，完整数据见 `verification.json`。

| 项目 | Android | HarmonyOS |
| --- | ---: | ---: |
| 设置“主题模式”顶边 | 160.7 | 161.7 |
| 设置“日历显示”顶边 | 642.3 | 628.3 |
| 编辑器标题顶边 | 255.0 | 263.0 |
| 编辑器首条待办顶边 | 355.7 | 363.0 |
| 快速录入标题顶边 | 434.7 | 443.7 |
| 快速录入识别行顶边 | 486.0 | 500.7 |
| 快速录输入按钮底边 | 771.3 | 791.0 |

系统导航栏高度和字体栅格化不同，编辑器底部工具位和快速录入按钮保留约
10–20vp 的平台差异。

## 行为验收

`behavior-verification.json` 记录：

- 设置页底栏隐藏，设置 → 同步与备份 → S3 → 返回、设置 → 外部日历 → 返回。
- 应用字号从标准切到大号时文字边界增大，恢复标准后回到原边界。
- 编辑器高级入口、分类/上级任务/结束时间/提醒/看板/网页链接入口、
  未保存确认的继续编辑与放弃修改、保存后 SQLite 字段。
- 快速录入解析 text、日期、时间、优先级和标签；IME 弹出时添加按钮仍可见；
  保存后 `schedule_date / schedule_time / priority / tag_ids_json / project_id`。

Hypium 全量 165 项通过，Gallery 检查通过，行为向量 25/25 通过。签名 HAP
SHA-256 为 `d7cc3fa2c1101a1d3f8a4073f2a70bddcaff305fd370732ca97cfc201f6fbcd3`，
已安装并启动于 HarmonyOS `127.0.0.1:15556`。

## 残余

- HarmonyOS 系统字体最大上报 1.45 倍，Android 为 2.0 倍；行高和换行数量
  会因此不同，不能按像素声称完全一致。
- 动态取色在当前离线模拟器不可用，开关不会改变品牌配色。
- S3 页目前只保存非敏感界面配置，不执行 S3 传输，也不保存
  Secret Access Key。
