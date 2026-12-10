# M15 设置、任务编辑器与快速录入对齐

## 范围

本轮继续以 Android 1.2.0 为唯一视觉和交互基准，对齐：

- 设置主页、同步与备份、服务器表单、S3、外部日历入口与返回栈；
- 任务编辑器 Sheet、顶部工具区、属性 pill、重复入口、高级设置页和底部工具位；
- 快速录入 Sheet、自然语言解析回显、两行属性 chip、固定底部操作和 IME。

只修改 HarmonyOS 平台实现、设备脚本和 `docs/harmony/`，未修改 Android、
共享设计 token、数据库 schema、同步/提醒/备份协议或 `prototype/index.html`。

## 设置

- 使用 56vp 设置顶栏、16vp 页面边距、18vp Surface 卡片和 48vp 选项。
- 分组顺序与 Android 一致：外观、日历显示、主导航、已完成任务、数据与服务。
- 品牌配色、应用字号、日历任务数量/标题长度/字号、底栏顺序和已完成策略
  均写入自有 Preferences。
- 设置打开时底栏隐藏；S3、同步与备份、外部日历返回后保持父设置页和滚动状态。
- 同步与备份补充本地 JSON 备份及 S3 入口；S3 当前仅提供界面配置。

## 任务编辑器

- 95% 高底部 Sheet、28vp 顶圆角、38×4 拖拽条。
- 顶部为返回、清单、优先级、保存、更多；日期/时间 pill 填充剩余空间。
- 标题和描述改为无边框输入；检查项、标签、重复和提醒沿用现有数据语义。
- “更多设置”改为独立页眉和内容区，包含分类、上级任务、结束时间、提醒、
  看板和网页链接；系统返回先退出高级页，再处理未保存确认。
- 底部固定“标签 / 待办”工具位，保存入口位于顶栏。

## 快速录入

- Sheet 约束高度随可用窗口收缩，键盘弹出时底部操作仍位于键盘上方。
- 标题与描述无边框输入，默认聚焦标题。
- 识别回显使用绝对日期，例如 `11月19日 星期四 · 18:00 提醒`。
- 标准字号固定两行：

```text
日期        优先级      标签
分类        清单        时间
```

- 行距、列距为 8，chip 使用 12vp 横向内边距、16vp 图标、5vp 内部间距；
  最大字号时自动换行。
- `详细设置` 将当前草稿交给完整编辑器，保存走同一 SQLite 任务写入链路。

## 验收

证据目录：

```text
docs/harmony/evidence/page-parity/settings-editor-quick-add/
```

结果：

- Android/HarmonyOS `light`、`dark`、`font200` 三状态并排图。
- HarmonyOS 原图 1170×2532，并排图统一 390×844。
- `verification.json`：截图 SHA-256、量测、检查项和残余。
- `behavior-verification.json`：设置路由、字号、编辑器保存/返回/未保存确认、
  快速录入解析与保存全部通过。
- Hypium 165 项通过；Gallery 检查通过；共享行为向量保持 25/25。
- 签名 HAP：`harmony/build/debug-signing/entry-default-signed.hap`，
  SHA-256 `d7cc3fa2c1101a1d3f8a4073f2a70bddcaff305fd370732ca97cfc201f6fbcd3`，
  已在 `127.0.0.1:15556` 安装并启动。

## 运行

```bash
export QH_HDC_TARGET=127.0.0.1:15556
cd harmony
node scripts/check-gallery.mjs
./scripts/verify-behavior-vectors.sh
hvigorw test --mode module -p product=default -p module=entry@default --no-daemon
./scripts/build-sign-install.sh
python3 scripts/verify-settings-editor-quick-add.py
python3 scripts/capture-settings-editor-quick-add.py
```

## 残余

- HarmonyOS 系统字体上限为 1.45 倍，Android 为 2.0 倍；最大字号视觉接近，
  但行高和字符宽度不能按像素完全一致。
- 动态取色依赖平台能力，当前离线模拟器不可用。
- S3 页不执行对象存储传输，也不保存 Secret Access Key。
- 设置同步页在 HarmonyOS 仍为 Navigation 二级全屏页；Android 当前基准使用
  设置页上的弹层。本轮对齐卡片、字号、字段和返回关系，容器形态保留平台差异。
