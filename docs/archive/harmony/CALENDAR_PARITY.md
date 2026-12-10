# HarmonyOS 日历 M13 对齐记录

日期：2026-11-18

## 1. 范围

本轮以 Android 日历页为唯一视觉和交互基准，收口 HarmonyOS 日历的：

- 页头层级与时间段切换；
- 三点菜单中的日期选择、搜索和筛选，以及“视图与显示”二级中的六种视图和显示选项；
- 筛选条与月历主体的连续布局；
- 日程月历的整宽网格、动态任务密度和当天展开面板；
- 4 列×3 行年视图；
- 390×844 浅色、深色和 200% 字体证据。

## 2. 页头与菜单

页头不再渲染独立的“列表/日/三日/周/月/年”胶囊行。正常字体下页头为一行：

```text
菜单 / 上一时间段 / 日期标题与副标题 / 下一时间段 / 更多
```

系统最大字号下页头切换为两行紧凑布局，标题使用 Android 同款 `2026.11` 格式，
副标题和更多菜单仍可见；菜单项高度随字号增长，不通过压缩格式规避截断。

一级菜单含回到今天、选择日期、搜索任务或关闭搜索、当前可用的筛选和“视图与显示”。
最后一项显示当前视图。二级的视图顺序如下。

```text
列表、年、月、周、3日、日
```

月视图在“月历显示”分组提供“简约月历”和“日程月历”，周视图在“周显示”分组提供“周网格”和“周列表”。
当前视图和当前显示方式均带勾选。三日视图统一使用“3日视图”，页头副标题使用
“3日视图 · N 项待完成”。

## 3. 月历与密度

- 日程月历本体整宽铺开，不再包外层圆角卡片，也没有左右 8vp 内缩。
- 日期格只保留横向分隔线，不再绘制完整表格的竖向边框。
- 月格任务条按“每天最多任务”设置显示，标题按“标题最多字数”截断；任务和只读外部日程先按未完成、时间、标题统一排序。任务槽高始终按每日上限固定分配，少任务时留白；超过上限时仍显示满额任务，并在最后一行叠加 `+N`。
- 同一 fixture 下 18 日有 3 条任务且上限不低于 3 时，显示 3 条任务条，不再固定 `slice(0, 2)`。
- 当天展开面板贴齐左右屏边，保留 16vp 圆角、浅色 tint 和细边框。
- 展开时只保留选中周和下一周日期行，当天任务卡在月历内部展开。
- 展开面板包含待完成任务、外部只读日程和可展开的“已完成”区段。

## 4. 周视图与年视图

- 周视图默认使用 7 列时间轴；菜单可切换周列表。
- 周网格首次打开从 00:00/当前时间附近开始，不再错误地从 06:00 开始。
- 年视图改为 4 列×3 行，月份单元不再使用独立圆角卡片。
- 年视图只统计未完成任务；同 fixture 下页头显示 2 项待完成，11 月 4 项、12 月 5 项。

## 5. 390×844 量测

测量设备：`127.0.0.1:15556`，物理分辨率 `1170×2532`，density `480`。

| 项目 | 结果 |
| --- | --- |
| 状态栏安全区 | `39vp` |
| 页头高度 | `65vp` |
| 页头下边界（含状态栏区域） | `104vp` |
| 筛选条高度 | `58vp` |
| 月历主体顶部 | `162vp` |
| 月历主体底部 | `751.3vp` |
| 月历主体高度 | `589.3vp` |
| 折叠月历 FAB 安全距离 | 约 `9vp` |

系统最大字号下页头 `105vp`、筛选条 `58vp`、月历主体 `549.3vp`。

## 6. 证据

目录：`docs/harmony/evidence/calendar-parity/`

- `side-by-side/month-light-compare.png`
- `side-by-side/month-expanded-light-compare.png`
- `side-by-side/month-dark-compare.png`
- `side-by-side/month-expanded-dark-compare.png`
- `side-by-side/month-font200-compare.png`
- `side-by-side/month-expanded-font200-compare.png`
- `side-by-side/menu-light-compare.png`
- `side-by-side/month-simple-light-compare.png`
- `side-by-side/list-light-compare.png`
- `side-by-side/day-light-compare.png`
- `side-by-side/three-day-light-compare.png`
- `side-by-side/week-grid-light-compare.png`
- `side-by-side/week-list-light-compare.png`
- `side-by-side/year-light-compare.png`
- `verification.json`

## 7. 复验命令

```bash
cd harmony
node scripts/check-gallery.mjs
./scripts/verify-behavior-vectors.sh
hvigorw test --mode module -p product=default \
  -p module=entry@default --no-daemon
export JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home
export DEVECO_SDK_HOME="$HOME/install/command-line-tools/sdk"
./scripts/build-sign-install.sh
python3 scripts/verify-calendar-parity.py
```

## 8. 残余差异

- HarmonyOS 列表视图当前仍按月份分组；Android 为从选中日起 7 天的日期条加范围列表。
- HarmonyOS 分类筛选按名称排序，Android 保留来源数据排列顺序。
- HarmonyOS API 26 的系统字体上限为 1.45 倍，Android 200% 验收图为 2.0 倍。
- 中文字体栅格化、状态栏和系统手势导航区存在平台差异。
- 本轮仅完成 HarmonyOS 模拟器安装和视觉验收；真机通知、代理提醒和正式发布签名未复验。
