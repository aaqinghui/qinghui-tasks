# 清辉清单用户主题系统设计

状态：设计稿 v3（产品/技术/跨端评审完成；设计决策已关闭，W0 契约待落地）
范围：Android + HarmonyOS 交付；iOS 预留平台中立契约，非交付
评审结论：有条件可行。Android + 鸿蒙按本稿进入 W0；iOS 不加入本轮交付，只做 schema 中立、平台映射、共享用例三项前置。跨端评审的 5 个 P0 已在本稿关闭，iOS 实现仍为未开始。
评审处置（2026-12-11）：
- 产品评审 P0（完整字段契约/8 套可执行样例、语义色与阈值单一源）和技术评审 P0（v3 schema/catalog/合并语义、继承顺序、共享控制源与行为向量）已在本稿关闭。
- 跨端/iOS 评审的 5 个 P0（平台兼容字段、表面与组件优先级、图标不可实现、阴影/模糊不可移植、v2 迁移丢失 compact/页面 accent）已在本稿关闭；iOS 不加入本轮交付，只做 schema 中立、平台映射、共享用例三项前置。
- P1 的动态取色、有效字号无障碍下限、页面/组件目录登记、主题身份与恢复、状态矩阵、分享接收、备份排除、存储配额和估时已补；字体/模糊/通知色仍是未验证项，见 §8.3、§16。
- 状态口径：本稿关闭的是设计决策；`theme-v3.schema.json`、catalog、8 套样例、`tokens.json` 的 semantic 组、`control-policy` 的 theme 段和 `theme-cases.json` 是 W0 硬门禁，落地前不得写“已实现”。
决策记录：
- 允许用户导入 TTF/OTF 字体文件。
- 允许修改语义色（矩阵、优先级、完成、节假日、外部日历等），但必须提供推荐值、用途说明和可读性/辨识度校验。
- 允许用户从相册选择背景图/壁纸，并随主题包分享。
- 跨设备以 `.qhtheme` 文件和系统分享为主；账号云同步不在本轮主题系统内，如需要另立服务端工作流。
- 图标形状、描边宽度和线性/填充变体属于品牌资产，不开放用户主题运行时改写；主题只调图标尺寸和颜色。
- `backdropBlur` 使用档位而不是任意半径；阴影不提供 spread，保证 Android/鸿蒙/iOS 可移植。

## 1. 目标与非目标

### 1.1 目标

用户能像使用 Obsidian/Typora 主题一样，完整改变清辉清单的视觉体验，而不只是换强调色：

1. 排版与字体：字体文件、正文/标题/代码字体、字号层级、字重、行高、字距、段距，按页面覆盖。
2. 背景与壁纸：纯色、渐变、图片/壁纸、每页背景、裁剪焦点、透明度、模糊、暗化遮罩、纹理。
3. 表面与材质：五个可配置表面层（canvas、surface、controlSurface、elevated、scrim）；完整绘制顺序为 background → canvas → surface → controlSurface → elevated → scrim → content。每层支持颜色、透明度、背景模糊、边框、阴影。
4. 组件皮肤：28 个控件角色的填充、文字、边框、圆角、阴影、内边距、字体和状态。
5. 形状、密度与动效：全局/角色圆角、边框、阴影、间距倍率、控件盒子、动效时长/缓动/按压缩放。
6. 页面级覆盖：25 个页面分别覆盖颜色、排版、背景、表面、组件、布局、区块顺序、动效。
7. 主题库与分享：命名主题、画廊、实时预览、创建/复制/重命名/删除、导入导出、系统分享、回滚。

### 1.2 非目标

- 不执行任意 CSS/JS/HTML，不引入 WebView 主题引擎。
- 不做逐元素自由布局、任意插入/删除业务区块。
- 不替换系统键盘、权限弹窗、分享面板、文件选择器、通知的系统外观。
- 不允许主题携带业务数据、凭据、远程资源或遥测。
- 不把主题库混入任务数据库、任务备份、S3 或 HTTP 同步。
- 本轮不做在线主题社区/画廊/评分/举报/审核；“主题库/画廊”均指本机库。
- 本轮不交付 iOS。iOS 只保留平台中立的 schema、能力矩阵和适配契约；在 Qh* SwiftUI 组件层完成前，不得声称 iOS 支持主题或与 Android/鸿蒙一致。

## 2. 现状

当前 v2 外观协议已经具备可靠骨架：

- 39 场景、25 页面、28 角色、13 布局、2 预设。
- 严格 JSON、64 KiB、未知键/重复键拒绝、v1 `:root` 迁移。
- 双端同一格式、页面/角色/区块继承、草稿预览、剪贴板导入导出。
- 颜色集中：Android 60 个裸色中 56 个在 `DesignSystem.kt`；鸿蒙 61 个唯一裸色中 49 个在 `QinghuiTheme.ets`。
- 主题存储为本机偏好：Android `applied_appearance_v2`，鸿蒙 `profile_v2`；不进任务备份/S3/HTTP。

主要缺口（以下为 2026-12-11 静态统计，W0 用脚本复核后再写入验收记录）：

- 只能改 `radius/rhythm/accent`，没有完整色板、排版、背景、表面、组件状态、边框/阴影、动效。
- 表面未集中：Android 78 处 `Surface` + 11 处 `QhSheetSurface`、35 处页面 `Canvas`；鸿蒙 185 处 `backgroundColor(qhColors)`、60 处页面根。
- 排版静态：Android 321 处 `MaterialTheme.typography` + 75 处裸 `fontSize`；鸿蒙 646 处 `QhType` + 505 处 `fontSize` + 106 处 `lineHeight`。
- 组件只有三字段：Android 106 处 `qhStyle`、鸿蒙 191 处 `qhRole`（其中 97 处以字面页面名调用）；Agent 页面 15/29 个文件没有角色引用。
- 双端密度基线不一致：按钮水平内边距 Android 20+delta、鸿蒙 14；chip 14+delta vs 10；switch 轨道 26+delta vs 28；任务勾选 21+delta vs 21。
- 启动页、系统栏、小组件、通知是独立路径。
- 文档计数漂移：`docs/android/APPEARANCE_V2.md` 仍写 38 场景/24 页面，实际 39/25；外观页 `group1` 空置。W0 用脚本生成计数并同步更新该文档。

## 3. 用户体验

### 3.1 主题首页

入口：`我的 → 外观` 或 `侧栏 → 设置 → 外观`，返回实际来源。

```text
┌ 外观与主题 ──────────────────────────┐
│ 当前主题                             │
│ [大预览卡] 暮色海面                  │
│ 已应用 · 浅色/深色 · 3 个页面例外     │
│ [编辑] [更换]                        │
├ 本机显示 ────────────────────────────┤
│ 显示模式 [跟随系统] [浅色] [深色]     │
│ 字体大小 [紧凑] [标准] [大号]         │
│ 动态取色 [开关]                      │
├ 我的主题 ──────────────── [新建][导入]│
│ [主题卡] [主题卡] [主题卡]            │
├ 内置主题 ────────────────────────────┤
│ [纸张] [暗夜] [玻璃] [极简] [杂志]…   │
└──────────────────────────────────────┘
```

### 3.2 主题编辑器

编辑器提供“快速调整”和“完整编辑”两条路径，同一份草稿：

- 快速调整：选基底主题、强调色、字体、背景、密度，实时预览；适合大多数用户。
- 完整编辑：进入下面的全部分区，适合高级作者；不牺牲任何能力。
- 任何快速调整都写入同一 v3 文档，不产生第二套简化格式。

```text
┌ 暮色海面 · 未应用 ─────── [预览] [应用] ┐
│ [概览][颜色][字体][背景][表面][形状/密度]  │
│ [组件][页面][动效][高级 JSON]             │
├──────────────────────────────────────────┤
│ （当前分区的控件 + 真实样张）             │
│ 继承项显示：继承 · #4D6EF5 / 12dp         │
│ 可读性：⚠ 2 项  触控：通过  包大小：2.1MB │
├──────────────────────────────────────────┤
│ [撤销] [重做]      [恢复已应用版本]       │
└──────────────────────────────────────────┘
```

预览：真实页面组件 + 真实系统栏；场景可选（今天/编辑/矩阵/日历/菜单/设置/控件）；浅色/深色；100%/200%；滚动状态；弹层状态。

### 3.3 主题库

- 卡片：名称、作者、明暗、色样、背景缩略、`使用中`、版本兼容标记。
- 缩略图：优先使用主题包内 `preview`；没有时用解析后的色样/背景生成轻量缩略图，不挂载完整场景。
- 操作：应用、编辑、复制、重命名、导出、分享、删除、恢复已应用版本。内置主题只能“复制后编辑”，不能直接改内置条目。
- 删除使用中的主题：当前外观不变，只删库条目；提供撤销。
- 导入：先校验→预览→命名→保存；同 ID 默认“保留两者”。

## 4. 主题能力模型

### 4.1 颜色

- 完整 light/dark 调色板：accent 族、canvas、surface、controlSurface、elevated、ink、muted、mutedStrong、line、scrim、阴影色。
- 语义色（基础值与推荐值登记在 `design/tokens.json` 的 `semantic` 组，v3 主题可覆盖）：
  - 状态：success/successSoft、warning/warningSoft、danger/dangerSoft、info/infoSoft、holiday。
  - 任务语义：priorityHigh/Medium/Low/None、completion、overdue、externalCalendarBadge。
  - 矩阵：matrixImportantUrgent、matrixImportantNotUrgent、matrixNotImportantUrgent、matrixNotImportantNotUrgent 及对应 soft 色。
  - 每项在 catalog 中声明用途、推荐值、出现组件（矩阵、任务行、日历格、只读标识等）和对比度/辨识度规则。
- 用户可以改，但编辑器必须并列显示推荐值、当前值、真实组件样张和 CVD（protan/deutan/tritan）模拟；矩阵四色/优先级不可辨识或正文对比不足时阻塞应用，只能恢复推荐或二次确认。颜色不是唯一状态表达，矩阵/优先级/逾期/完成仍保留文字或图标。
- 默认主题由 `tokens.json` 生成，不在 `design/themes/<id>/theme.json` 里另写一套默认值；每个语义色提供“恢复推荐”。
- 外部日历订阅色由服务器数据决定，只用于来源条/点；主题不得覆盖单个订阅色，只控制无来源色时的 `externalCalendarBadge` 回退和只读标识。

### 4.2 排版

- 字体槽：`ui`、`display`、`mono`；每槽可为 `system`、内置字体或用户导入字体。
- 角色：`displayLarge/displayMedium/headline/titleLarge/titleMedium/titleSmall/bodyLarge/bodyMedium/bodySmall/labelLarge/labelMedium/labelSmall/code/inlineCode`。
- 字段：字体槽、字号、字重、行高倍率、字距（em）、段距（em）、斜体、OpenType 特性。
- 按页面覆盖；控件可声明自己的文字角色。
- 有效字号：主题 `typography.scale` 只在角色字号解析阶段乘一次，不再次乘 sp。最终倍率 = `clamp(systemFontScale × 应用字号倍率 × 主题 scale, policyMin, policyMax)`；当 `systemFontScale > 1` 时下限提高到 `systemFontScale`，任何主题/应用倍率不得抵消系统无障碍放大。大字号布局判断读取最终倍率；倍数、上下限写入 `control-policy.json` 的 `theme` 段，算法向量写入 `behavior-vectors.json`。

### 4.3 背景

- 类型：无、纯色、线性渐变、径向渐变、图片/壁纸。
- 每页覆盖；light/dark 可分别定义。
- 图片：fit（cover/contain/tile）、焦点、缩放、透明度、模糊半径、暗化遮罩、噪点。
- 纯色/渐变/图片都可叠加内置纹理（paper/grain/dots/scanline）或纹理资源，强度 0–1；纹理属于背景层，不改变文字对比度计算。
- 模糊优先在导入时烘焙为缓存图，保证双端一致与性能；支持实时模糊的设备可作为增强，不作为基线。
- 页面背景绘制在共享页面宿主，状态栏区域由同一背景填充。

### 4.4 表面

七层顺序：

```text
background → canvas → surface → controlSurface → elevated → scrim → content
```

- 每层支持：颜色/渐变、alpha、backdropBlur、border（宽度/颜色/线型）、shadow token、texture（内置纹理或纹理资源）。
- `elevated` 专用于菜单、底部面板、对话框；`scrim` 统一由 `surfaces.scrim` 定义。
- 阴影在顶层 `shadows` 定义（颜色/模糊/偏移），组件只引用 token 名，不能逐调用点写魔法值。
- 组件通过角色引用表面层，不逐调用点传颜色；组件可单独声明 `backdropBlur`，但按模糊能力矩阵降级。

### 4.5 组件皮肤

28 角色，每角色支持：

- `skin`：solid / soft / outline / ghost / elevated / plain（基础填充策略，避免与背景 `texture` 混淆）。
  - `skin` 是所引用 surface 的填充策略：surface 提供底色/alpha/border/shadow/texture；solid 直接用 surface 色，soft 加低 alpha overlay，outline 用透明填充+边框，ghost 无填充无边框，elevated 用 elevated 层+阴影，plain 不绘制表面。显式 `fill/border/shadow/backdropBlur` 再覆盖。
- `surface`：canvas / surface / controlSurface / elevated / scrim / none；引用表面层，默认由角色决定。
- `fill`、`content`、`accent`、`border`、`radius`、`shadow`、`padding`、`minHeight`、`text`、`opacity`、`density`。
- `states`：pressed / focused / disabled / selected；error/loading 仅对有该语义的角色开放。
- `parts`：按角色声明子槽（如 card.header/body、menu.item/divider、sheet.handle/header/body、dialog.title/body/actions、input.label/placeholder）。
- 状态默认派生：pressed 变暗/覆盖 8–12%、focused 用 accent 焦点环、disabled 0.38、selected 用 accent soft；高级用户可覆盖。
- 优先级固定为：状态 > 页面组件 > 全局组件 > 组件引用的表面层 > 角色默认；组件显式 `fill/border/shadow/backdropBlur` 覆盖表面层，页面 `surfaces` 只覆盖全局同名层。该顺序写入 `theme-cases.json`，三端共用。

语义锁：

- 矩阵四象限、优先级、逾期、完成、节假日、外部日历、危险色：允许改色但必须显示用途和校验；容器形状/边框/阴影/密度可自由改。
- 任务勾选、radio、FAB 的圆形特例保持锁定。
- 触控命中区始终 ≥48dp，视觉尺寸可缩放。

### 4.6 形状、密度、动效

- 形状：全局 `shape.base`（dp）是显式全局圆角覆盖；省略时逐角色取 catalog 默认。`shape.scale` 缩放生效值；显式角色圆角是绝对值；支持逐角、pill、circle（仅方形控件）。v2 `radius` 映射到 `shape.base`，`compactRadiusReduction` 由 catalog 的 `shape.compactReduction`（默认 4dp，来自 tokens）定义：`basePreset=compact` 且未显式设 `shape.base` 时，角色圆角先减该值；显式 `shape.base`/`shape.roles` 是绝对值，不再减。
- 密度：`compact/regular/roomy` + 自定义 0.85–1.15；角色基础盒子 × 系数；minHeight 交互控件 ≥48，任务行 ≥48。
- 角色基础盒子（padX/padY/gap/minHeight）由 W0 的 catalog 统一定义，Android 与鸿蒙先取同一基线再乘系数；不能继续用“default + gap - regularGap”或平台各自 padding。
- v2 的 `rhythm` 确定性映射到 v3 `density.mode`：compact→compact、regular→regular、roomy→roomy；显式 v2 radius 继续是绝对值。
- 动效：时长/缓动/按压缩放/倍率；可改页面/弹层/按压/完成/展开；跟手拖动、系统返回、IME、滚动惯性和进度反馈的存在性不可改；减少动态效果永远优先。

### 4.7 页面级

- 25 个页面均可覆盖颜色、排版、背景、表面、组件、布局、区块顺序、动效。
- 默认继承；编辑器显示“继承 · 当前有效值”；每项可恢复继承。
- 布局 13 项、场景 39 个，区块顺序必须完整排列。

### 4.8 图标

- 主题只能调整图标尺寸（20–28）和颜色（通过角色 `content`/`accent` 或页面 palette）；描边宽度、线性/填充变体属于品牌图标资产，由应用图标包决定，不在运行时由用户主题改写。
- 不允许第三方图标包、任意 SVG 上传、替换业务语义图标；分类 emoji 仍由用户内容决定。
- 图标尺寸按角色/页面继承，与组件皮肤共用状态解析；iOS 使用同一套 SVG 资源，不用 SF Symbols 替代产品图标。

## 5. 主题文档 v3

### 5.0 规范 schema 与 catalog

v3 不是“示例 JSON”，必须在 W0 产出以下机器可读契约，并在两端构建时校验：

- `design/theme-v3.schema.json`：完整 JSON Schema。定义每个字段的类型、枚举、数值区间、颜色/资源引用格式、必填/可选、对象合并语义。包含顶层 `meta/compatibility/basePreset/layout/orders` 以及 `palettes / typography / background / surfaces / shadows / components / density / shape / icons / motion / pages / resources` 的完整键表。
- `design/theme-v3-catalog.json`：角色能力矩阵。每个角色列出允许的字段（surface/skin/fill/content/accent/border/radius/shadow/padding/opacity/text/backdropBlur/parts）、允许的状态（pressed/focused/disabled/selected/error/loading）、允许的 parts、图标尺寸能力、语义推荐值；同时列出 `themeablePages`/`registeredPages`（含 `themeable`/`safeAppearance` 标记）、`capabilities` 枚举、场景、布局、字体槽、资源类型和所有 clamp。
- `requiredCapabilities` 的合法能力名由 catalog 固定：`wallpaper`、`gradient`、`backdropBlur`、`customFont`、`localFont`、`texture`、`pageOverrides`、`widgetProjection`、`notificationColor`。W0 校验未知能力名直接拒绝；客户端只按自己的实现返回支持/不支持。
- `design/theme-v3.schema.json` 与 `design/theme-v3-catalog.json` 必须由同一源生成（推荐 catalog 生成 schema），构建时 `--check`；禁止两份手写字段表漂移。
- `design/parity/theme-cases.json`：共享解析/迁移/拒绝用例，两端 codec 必须对同一输入产生同一解析值；包含重复键、未知键、未知版本、缺失资源、compact 迁移、页面/角色 accent 迁移。
- `design/themes/<id>/theme.json`：8 套方向的完整可执行样例（纸张/暗夜 OLED/玻璃/极简/杂志/终端/手帐/阅读友好），每套附 `expected-resolved.json`；W0 只验证解析/静态校验，渲染金标在 W3/W5/W6，双端金标在 W10。任何字段如果无法让 8 套样例中的至少一套通过解析，W0 不通过。
- `design/tokens.json` 的 `semantic` 组、`design/parity/control-policy.json` 的 `theme` 段、`design/parity/behavior-vectors.json` 的主题向量是 W0 硬门禁；没有生成物和 `--check` 通过，不得写“单一源已落地”。
- `design/parity/components.json`、`design/parity/ANATOMY.md`、两端组件文档：新增 `QhSurface/QhText/QhColorPicker/QhGradientEditor/QhImageCrop/QhFontPicker/QhSlider` 前先登记角色、parts、状态和平台差异；`check_qh_visual_ownership` 同样适用于主题编辑器。
- `tools/generate_theme_contract.py`：从上述文件生成 Android `ThemeContract.kt` 与鸿蒙 `ThemeContract.ets`；构建时 `--check` 防止漂移。iOS 阶段再评估 Swift 生成目标，本轮不生成 Swift 代码，共享 JSON/cases 保持平台中立。
- 其他 W0 契约：主题 ID 生成算法、字体 fallback 循环检测、页面背景缺 dark 变体时的回退、主题库搜索/排序、图片统一转 WebP 的规则、`QhSurface/QhText` 的交互语义 API。用户可读规则目录由 catalog 生成，不手工维护。

合并语义（与 §5.10 一致）：

- 对象深合并；数组整体替换；显式 `null` 删除覆盖、恢复继承；缺省键继承。
- 未知键、未知角色/页面/场景/部件、非法枚举/区间、重复键直接拒绝，不部分应用。两端必须共用严格校验器；鸿蒙 `JSON.parse` 会吞掉重复键，W1 必须加前置重复键扫描。
- 只有“已知旧版本”（v1/v2）允许迁移并列出丢失字段；未知版本、未知键、未知角色一律拒绝。缺失资源按 fallback 链降级，但不得把未知版本/未知键的主题强行保存为 v3。
- 颜色引用只允许 `palette.<role>` 或 `#RRGGBB`/`#RRGGBBAA`；资源引用只允许 `resource:<id>`（字体另允许 `builtin:<id>`、`local:<sha256>` 与 `system/systemMono`）；不允许路径、URL、base64、裸 SHA-256。
- 数值 clamp（字号、密度、圆角、边框、阴影、透明度、模糊、动效）写在 catalog，两端读取同一份。
- 控制常量（主题字号/密度/对比度/ΔE/触控/包大小/主题数量上限）写入 `design/parity/control-policy.json` 的 `theme` 段，由 `tools/generate_control_policy.py` 生成两端 `QhControlPolicy`；跨语言算法（对比度、色混、有效字号、背景采样、ΔE）写入 `design/parity/behavior-vectors.json` 并由两端测试消费。禁止只在文档里写阈值。

#### 5.0.1 字段总表

下表是 schema 的索引；`design/theme-v3.schema.json` 是权威定义，字段名、枚举和区间必须与这里一致。

| 组 | 字段 | 类型/区间 |
|---|---|---|
| 顶层 | `format/version/catalogVersion` | `qinghui.theme` / 3 / 整数 |
| | `compatibility` | `minClient` 按平台（android/harmony/ios，缺省 0）；`requiredCapabilities` 为能力名数组 |
| | `meta` | id、revision≥1、name 1–60、author 0–80、description 0–500、license、tags≤8、createdAt/updatedAt、preview |
| | `palettes/mode/brand/basePreset/layout/orders` | light+dark；system/light/dark；brand 仅 v2 兼容；basePreset 与全局 layout/orders 保留 v2 布局 |
| | `typography/background/surfaces/shadows/components/density/shape/icons/motion/pages/resources` | 见下 |
| 调色板 | 全部 `palette.*` 角色 | `#RRGGBB`/`#RRGGBBAA`；accent 族、中性色、shadow*、状态色、priority*、completion/overdue、holiday、externalCalendarBadge、matrix* |
| 排版 | `scale` | 0.9–1.15 |
| | `families.ui/display/mono` | source 为 system/systemMono/builtin:<id>/resource:<id>/local:<sha256>；fallback 为槽名数组 |
| | `base` | family、lineHeight 1–2.2、letterSpacing -0.05–0.2em、paragraphSpacing 0–2em、maxWidth 0–120ch、textAlign start/center/end |
| | `roles` 14 个 | size 9–96、weight 100–900、lineHeight、letterSpacing、paragraphSpacing、italic、features[]、textAlign、family、maxWidth |
| 背景 | 每个 light/dark 变体 | type none/solid/gradient/image；color/angle/center/radius/stops 2–16；asset；fit；focal；zoom 1–3；opacity；blur 0–40；overlay；texture；textureStrength；noise 0–0.15 |
| 表面 | `canvas/surface/controlSurface/elevated/scrim` | 每个变体 color/gradient、alpha 0–1、backdropBlur 字符串档位 none/8/16/24/40、border、shadow token、texture、textureStrength |
| 阴影 | `shadows.<token>` | color、blur 0–64、x/y -32–32；不提供 spread |
| 组件 | 28 角色 | skin 枚举、surface、fill/content/accent/border/radius/shadow/padding/minHeight/text/opacity/density/backdropBlur/states/parts |
| | `border` | width 0–8、color、style solid/dashed/dotted/stitched |
| | `states` | fill/content/accent/border/shadow/scale/overlay/ring/ringColor/alpha/duration |
| 密度 | `mode/scale` | compact/regular/roomy；0.85–1.15 |
| 形状 | `base/scale/roles` | base 可省略（逐角色目录默认）或 0–32dp（显式全局覆盖）；scale 0.5–1.5；绝对圆角 0–32dp 或 pill/circle；catalog `shape.compactReduction` 默认 4dp |
| 图标 | `size` | 20–28；颜色由角色 `content`/`accent` 或页面 palette 决定，不支持运行时描边/变体 |
| 动效 | `scale/reduce/roles` | 0.5–2；system/always/never；duration 0–600、curve 名称或 [x1,y1,x2,y2] |
| 页面 | 25 个页面 id | palette/typography/background/surfaces/shadows/components/icons/density/shape/motion/layout/orders |
| 资源 | `resources[]` | id、kind font/image/preview、path、sha256、bytes、family/license 或 width/height |

### 5.1 顶层

```json
{
  "format": "qinghui.theme",
  "version": 3,
  "catalogVersion": 3,
  "compatibility": {
    "minClient": { "android": 0, "harmony": 0, "ios": 0 },
    "requiredCapabilities": []
  },
  "meta": {
    "id": "thm_...",
    "revision": 1,
    "name": "暮色海面",
    "author": "",
    "description": "",
    "license": "CC-BY-4.0",
    "tags": ["dark", "ocean"],
    "createdAt": "2026-12-11T00:00:00Z",
    "updatedAt": "2026-12-11T00:00:00Z",
    "preview": "resource:preview"
  },
  "palettes": { "light": {}, "dark": {} },
  "mode": "system",
  "brand": null,
  "basePreset": "calm",
  "layout": {},
  "orders": {},
  "typography": {},
  "background": {},
  "surfaces": {},
  "shadows": {},
  "components": {},
  "density": {},
  "shape": {},
  "icons": {},
  "motion": {},
  "pages": {},
  "resources": []
}
```

- `mode`：`system/light/dark`；省略则跟随设备。显式固定时，应用前摘要必须说明“将切换显示模式”。
- `compatibility`：平台中立兼容块。各端只读取自己的 `minClient.<platform>`，缺省视为 0；`requiredCapabilities` 使用 catalog 中的能力名（如 `wallpaper`、`backdropBlur`、`customFont`），客户端不支持必需能力时拒绝并提示升级，可选能力按能力矩阵降级。不得再用 Android `versionCode` 作为跨端唯一判据。
- `brand`：v2 兼容字段；v3 调色板存在时以 `palettes` 为准，`brand` 只用于 v2 迁移/投影。
- `basePreset`：v2 `preset` 的兼容字段（calm/compact），由 catalog 展开为 13 个布局默认值和场景顺序；`compact` 同时把 `density.mode` 设为 compact，并应用 catalog 的 compact 圆角减量。`layout`/`orders` 是全局覆盖，页面级同名对象再覆盖；显式 `density`/`shape` 覆盖 `basePreset` 的默认值。v3 新主题可以只写 `basePreset` 或完全显式写 `layout/orders`。
- v2 `mode` 直接迁移到 v3 `mode`；v2 `brand` 迁移时投影为 v3 `brand`，并在首次保存 v3 时生成对应 `palettes`，之后以 `palettes` 为准。
- 动态取色优先级：主题显式提供 `palettes`（或 v2 `brand`/`mode`）时，动态取色忽略并在应用时关闭；只有内置默认主题、主题未提供 palette 且用户开启动态取色时，才由系统色板生成。主题首页必须显示“完整主题与动态取色互斥”。

### 5.2 调色板

```json
"palettes": {
  "light": {
    "accent": "#4D6EF5",
    "accentPressed": "#3D5DDC",
    "accentSoft": "#EDF1FF",
    "onAccent": "#FFFFFF",
    "canvas": "#F7F8FB",
    "surface": "#FFFFFF",
    "controlSurface": "#F1F3F8",
    "elevated": "#FFFFFF",
    "ink": "#182033",
    "muted": "#8B93A7",
    "mutedStrong": "#6F778A",
    "line": "#E8EBF2",
    "shadowSoft": "#18203314",
    "shadowMedium": "#18203329",
    "shadowStrong": "#0000002E",
    "success": "#4FAF91",
    "successSoft": "#EAF7F2",
    "warning": "#E0A23E",
    "warningSoft": "#FFF7E8",
    "danger": "#E26966",
    "dangerSoft": "#FFF1F0",
    "info": "#7B6DD8",
    "infoSoft": "#F1EFFF",
    "holiday": "#C43D3A",
    "priorityHigh": "#E26966",
    "priorityMedium": "#E0A23E",
    "priorityLow": "#4FAF91",
    "priorityNone": "#8B93A7",
    "completion": "#4FAF91",
    "overdue": "#C43D3A",
    "externalCalendarBadge": "#7B6DD8",
    "matrixImportantUrgent": "#E26966",
    "matrixImportantNotUrgent": "#4D6EF5",
    "matrixNotImportantUrgent": "#E0A23E",
    "matrixNotImportantNotUrgent": "#4FAF91"
  },
  "dark": { "…": "同角色" }
}
```

- 颜色仅接受 `#RRGGBB` / `#RRGGBBAA`；scrim 由 `surfaces.scrim` 定义，阴影 alpha 由 `shadows` 定义。
- `palette` 只提供基色；表面透明度/模糊/边框/阴影、背景纹理在 `surfaces`/`shadows`/`background` 中定义。`scrim` 统一由 `surfaces.scrim` 定义，v2 投影时由它生成。
- 组件/背景/表面字段可以引用 `palette.<role>`（如 `palette.accent`），解析时按当前明暗变体取值；也可以直接写 `#RRGGBB`。页面级 `pages.<page>.palette` 覆盖该页面的全局同角色，不跨页引用；引用循环直接拒绝。
- 派生色可省略，由共享算法生成；显式提供则校验。
- 每个语义色带 `recommended` 元数据（来自 `tokens.json` 的 `semantic` 组），编辑器可一键恢复。
- 对比度：正文 4.5:1、UI/焦点 3:1；矩阵四色与优先级各档做 CVD（protan/deutan/tritan）和 ΔE 校验，失败阻塞应用或二次确认。

### 5.3 排版

```json
"typography": {
  "scale": 1.0,
  "families": {
    "ui": { "source": "system" },
    "display": { "source": "builtin:serif", "fallback": ["ui", "system"] },
    "mono": { "source": "systemMono", "fallback": ["system"] }
  },
  "base": { "family": "ui", "lineHeight": 1.45, "letterSpacing": 0, "paragraphSpacing": 0.6, "maxWidth": 0, "textAlign": "start" },
  "roles": {
    "headline": { "size": 21, "weight": 700, "lineHeight": 1.29 },
    "bodyLarge": { "size": 15, "weight": 400, "lineHeight": 1.47, "italic": false, "features": ["tnum"], "textAlign": "start" },
    "code": { "family": "mono", "size": 12, "lineHeight": 1.5 }
  }
}
```

- `size` 是 100% 下的逻辑字号；行高/字距用倍率，不存绝对 sp。`lineHeight` 的绝对行高 = `size × multiplier`，各端必须使用精确行高 API；SwiftUI `.lineSpacing` 是额外间距，iOS 适配时需换算。
- `paragraphSpacing` 只用于 Markdown/说明文的块间距，不作用于任务行、标签和按钮；不支持块级段距的渲染器明确降级，不静默忽略。
- `maxWidth` 为 0 表示不限制；大于 0 时按 `ch` 限制长文/说明文字行宽。`ch` 定义为当前角色字体中 `0` 的 advance，测量算法写入 `behavior-vectors.json`；无法测量时按 `0.5 × size` 估算并提示。
- `textAlign` 仅支持 `start/center/end`，用于标题/说明等长文；任务行标题固定跟随布局方向，不允许逐行对齐。
- `italic` 布尔；`features` 为 OpenType 特性白名单（如 `tnum`、`ss01`），两端不支持时忽略并提示。
- 字体源统一为：`system`（平台默认 UI 字体）、`systemMono`（平台等宽）、`builtin:<id>`（随应用打包）、`resource:<id>`（主题包内资源，`<id>` 即 `resources[].id`）、`local:<sha256>`（本机字体库，未打包）。不接受路径、URL 或裸 SHA-256。
- 页面覆盖：`pages.<page>.typography`。

### 5.4 背景与表面

```json
"background": {
  "light": { "type": "solid", "color": "palette.canvas", "texture": "none", "noise": 0 },
  "dark": {
    "type": "image",
    "asset": "resource:bg.calendar",
    "fit": "cover",
    "focal": [0.5, 0.4],
    "zoom": 1.0,
    "opacity": 1.0,
    "blur": 16,
    "overlay": { "color": "#000000", "alpha": 0.2 },
    "texture": "paper",
    "textureStrength": 0.2,
    "noise": 0.04
  }
},
"surfaces": {
  "canvas": { "light": { "color": "palette.canvas", "alpha": 0.78, "texture": "none" }, "dark": { "color": "palette.canvas", "alpha": 0.12, "texture": "none" } },
  "surface": { "light": { "color": "palette.surface", "alpha": 0.86, "border": { "width": 1, "color": "palette.line", "style": "solid" }, "shadow": "low" }, "dark": { "…": "…" } },
  "controlSurface": { "light": { "color": "palette.controlSurface" }, "dark": { "color": "palette.controlSurface" } },
  "elevated": { "light": { "color": "palette.elevated", "alpha": 0.94, "backdropBlur": "16", "shadow": "mid", "border": { "width": 1, "color": "palette.line", "style": "solid" } }, "dark": { "…": "…" } },
  "scrim": { "light": { "color": "#000000", "alpha": 0.32 }, "dark": { "color": "#000000", "alpha": 0.48 } }
},
"shadows": {
  "low": { "color": "palette.shadowSoft", "blur": 8, "y": 2 },
  "mid": { "color": "palette.shadowMedium", "blur": 18, "y": 6 },
  "high": { "color": "palette.shadowStrong", "blur": 32, "y": 12 }
}
```

- 背景类型：`none/solid/gradient/image`；渐变支持 linear（`angle`）和 radial（`center`、`radius`），`stops` 为 2–16 个 `[offset, color]`，offset 0–1 且必须递增；页面级同样接受 `light/dark` 两个变体。
- 图片字段：`asset` 必须引用 `resource:<id>`；`fit` 为 cover/contain/tile；`focal` 为 0–1 归一化坐标；`opacity` 0–1；`blur` 0–40（导入时可烘焙）；`overlay` 为颜色+alpha；`noise` 0–0.15；`texture` 为 none/paper/grain/dots/scanline 或 `resource:<id>`，`textureStrength` 0–1。
- 边框：`width` 0–8、`color`、`style` 为 solid/dashed/dotted/stitched；stitched 是两端共享的视觉枚举（虚线 + 内缩），不是平台原生边框样式。
- 阴影：顶层 `shadows` 定义 token，字段为 `color/blur/x/y`；Compose、ArkUI、SwiftUI 都没有 spread，v3 不提供 `spread`，也不定义扩散近似，避免三端不一致。组件只引用 token 名；明暗差异通过 `palette.shadow*` 解析。
- `backdropBlur` 是档位能力（`none/8/16/24/40`），不是任意半径：各端映射到最近档，按 §8.3 的窗口/API 矩阵降级；基线始终提供足够 alpha 的半透明表面，保证 4.5:1 正文对比度。背景图的 `blur` 是导入时烘焙的位图模糊，可连续 0–40，不受此档位限制。
- `texture` 与 `noise` 只作用于背景/表面绘制，不改变文字颜色，也不参与对比度豁免。
- `canvas` 默认透明度由 catalog 固定：background `none/solid` → 1.0，`gradient` → 0.20，`image` → 0.12；主题可显式覆盖，但必须通过正文 4.5:1 校验。编辑器同时显示“背景可见度”和“文字对比度”，`expected-resolved.json` 锁定三种默认。

### 5.5 组件

```json
"components": {
  "button": {
    "skin": "soft",
    "surface": "none",
    "fill": "palette.accent",
    "content": "palette.onAccent",
    "accent": "palette.accent",
    "border": { "width": 1, "color": "palette.accent", "style": "solid" },
    "shadow": "low",
    "backdropBlur": "none",
    "padding": { "x": 20, "y": 8 },
    "text": { "role": "labelLarge", "weight": 600 },
    "states": {
      "pressed": { "scale": 0.97, "overlay": 0.1 },
      "focused": { "ring": 1.5, "ringColor": "palette.accent" },
      "disabled": { "alpha": 0.38 },
      "selected": { "fill": "palette.accentSoft", "content": "palette.accent" },
      "error": { "border": { "width": 1, "color": "palette.danger", "style": "solid" }, "content": "palette.danger" },
      "loading": { "alpha": 0.6 }
    },
    "parts": { "label": { "role": "labelLarge" } }
  },
  "row": { "skin": "plain", "surface": "none", "density": "regular", "text": { "role": "bodyLarge" } },
  "card": { "skin": "outline", "surface": "surface", "border": { "width": 1, "color": "palette.line", "style": "solid" } },
  "menu": { "skin": "elevated", "surface": "elevated", "shadow": "mid" },
  "sheet": { "skin": "elevated", "surface": "elevated", "shadow": "mid" },
  "dialog": { "skin": "elevated", "surface": "elevated", "shadow": "high" }
}
```

- 角色允许的字段/状态由共享 catalog 声明；编辑器只展示合法组合。
- `skin` 枚举：solid/soft/outline/ghost/elevated/plain；它是所引用 surface 的填充策略（surface 提供底色/alpha/border/shadow/texture，skin 决定如何合成），显式 `fill/border/shadow/backdropBlur` 再覆盖。
- `surface` 引用表面层；组件显式 `fill/border/shadow/backdropBlur` 覆盖表面层，页面 `surfaces` 只覆盖全局同名层。优先级：状态 > 页面组件 > 全局组件 > 引用的表面层 > 角色默认。
- `accent` 是调色板引用，用于 v2 角色/页面强调色迁移和局部强调；`density` 为 compact/regular/roomy，用于 v2 角色 rhythm 迁移。
- 状态字段是完整子集：`fill/content/accent/border/shadow/scale/overlay/ring/ringColor/alpha/duration`；未写字段继承角色值，不允许状态引入角色未声明的字段。
- `backdropBlur` 为档位 `none/8/16/24/40`，默认 none；仅玻璃类角色开启，按 §8.3 映射到平台能力。卡片可单独模糊而菜单不模糊，不要求整层玻璃化。
- 继承顺序（与现有 v2 一致）：平台默认 → 全局基样式 → 全局角色 → 页面基样式 → 页面角色 → 状态。状态只细化所属角色的最终值，不改变作用域优先级。

### 5.6 密度、形状、动效

```json
"density": { "mode": "regular", "scale": 1.0 },
"shape": { "base": 12, "scale": 1.0, "roles": { "button": 12, "card": 14 } },
"motion": {
  "scale": 1.0,
  "reduce": "system",
  "roles": {
    "press": { "duration": 100, "curve": [0.2, 0, 0, 1] },
    "standard": { "duration": 180, "curve": "standard" },
    "sheet": { "duration": 280, "curve": [0.05, 0.7, 0.1, 1] }
  }
}
```

- `density`：`mode` 为 compact/regular/roomy，`scale` 0.85–1.15；`basePreset=compact` 默认 `mode=compact`，显式 `density.mode` 覆盖。角色基础盒子（padX/padY/gap/minHeight）由 catalog 提供，先取同一基线再乘 scale，不允许平台各自加 delta。
- `shape`：`base` 可省略（逐角色继承目录默认）或 0–32dp；显式 `base` 是全局角色圆角覆盖。`scale` 0.5–1.5；`roles.<role>` 为绝对圆角（0–32dp，或 pill/circle）。catalog 的 `shape.compactReduction`（默认 4dp）只在 `basePreset=compact` 且未显式设 `shape.base` 时生效；显式值为绝对值。
- `curve` 接受共享曲线名（standard/decelerate/accelerate/spring）或 cubic-bezier 数组 `[x1,y1,x2,y2]`，x 必须在 0–1，y 限制在 -2–3；两端用同一求解器，向量写入 `behavior-vectors.json`。
- `duration` 0–600ms；`scale` 0.5–2；页面/弹层/按压/完成/展开可分别覆盖，但跟手拖动、系统返回、IME、滚动惯性和进度反馈的存在性不可改。
- `reduce` 为 system/always/never；`system` 时读取设备减少动态效果并覆盖主题，`always` 只允许更少动效，不允许更多。

### 5.7 图标

```json
"icons": {
  "size": 20
}
```

- `size` 20–28；颜色由角色 `content`/`accent` 或页面 palette 决定。
- 不支持运行时描边宽度、线性/填充变体、第三方图标包、任意 SVG 上传或替换业务语义图标。图标形状是品牌资产，变化随应用版本发布。
- 组件皮肤可通过 `parts.icon` 覆盖单个角色的图标尺寸，不能覆盖形状。

### 5.8 页面

```json
"pages": {
  "calendar": {
    "palette": {
      "light": { "accent": "#7B6DD8" },
      "dark": { "accent": "#9A8CFF" }
    },
    "typography": { "roles": { "titleLarge": { "size": 20 } } },
    "background": {
      "light": { "type": "gradient", "angle": 160, "stops": [[0, "#EEF3FF"], [1, "#F7F8FB"]] },
      "dark": { "type": "gradient", "angle": 160, "stops": [[0, "#171A26"], [1, "#0E1018"]] }
    },
    "surfaces": { "elevated": { "light": { "alpha": 0.9 }, "dark": { "alpha": 0.92 } } },
    "density": "compact",
    "components": { "card": { "alpha": 0.92 } },
    "layout": { "month": "left" },
    "orders": { "calendar": ["grid", "summary"] },
    "motion": { "scale": 0.9 }
  }
}
```

- 页面级 `palette/background/surfaces` 都接受 `light/dark` 变体；只写单值时表示两模式共用，不允许在变体内再嵌套变体。
- `pages.<page>.palette` 只覆盖该页面的同角色基色，解析顺序为“页面变体色 → 全局变体色 → 目录默认”；不得跨页面引用。
- `pages.<page>.components.<role>` 与全局角色同结构，但只能覆盖 catalog 允许的字段/状态；`pages.<page>.shadows` 可覆盖该页使用的阴影 token。

### 5.9 资源

```json
"resources": [
  { "id": "font.serif", "kind": "font", "path": "assets/fonts/<sha256>.ttf", "sha256": "...", "bytes": 123456, "family": "Qinghui Serif", "license": "OFL-1.1" },
  { "id": "bg.calendar", "kind": "image", "path": "assets/images/<sha256>.webp", "sha256": "...", "bytes": 1234567, "width": 2400, "height": 1600 },
  { "id": "preview", "kind": "preview", "path": "assets/preview.webp", "sha256": "...", "bytes": 80000, "width": 720, "height": 1280 }
]
```

- JSON 内不内嵌 base64；资源以 SHA-256 命名，主题文档只通过 `resource:<id>` 引用。
- 上限：JSON 256 KiB（v3 含 25 页覆盖仍远小于 1 MiB，解析可控）；主题包 64 MiB；字体总量 40 MiB、单字体 32 MiB；图片总量 20 MiB、单图 12 MiB；预览图 2 MiB。字体+图片+预览合计 62 MiB，始终小于包上限；超出任一项即拒绝并显示实际额度。
- CJK 字体 10–25 MiB/字重，主题包默认只建议 1–2 个 CJK 字重；编辑器提示子集化或改用系统字体。
- 校验魔数、尺寸、哈希、路径；拒绝远程 URL、脚本、SVG、路径穿越、zip bomb、符号链接、加密条目。
- 包安全常量：最多 512 个条目、目录深度 16、解压总量 96 MiB、压缩比 100:1、条目名唯一且大小写不冲突；重复条目直接拒绝。

### 5.10 继承、版本与迁移

继承：

```text
1. 平台默认 / 目录默认
2. 全局基样式（v2 style 映射到 shape/density/typography 基值，以及 basePreset/layout/orders）
3. 全局角色（components.<role>）
4. 页面基样式（`pages.<page>` 的非角色字段：palette/typography/background/surfaces/shadows/density/shape/motion/layout/orders）
5. 页面角色（pages.<page>.components.<role>）
6. 角色状态（states.<state> 细化第 5 步的结果）
```

- 明暗不是覆盖层，而是 `palettes`/`surfaces`/`background` 的变体选择；解析时先选定 light/dark，再走上面的字段继承。
- 字段级合并：对象深合并；数组（orders、gradient stops）整体替换；显式 `null` 表示删除该覆盖、恢复继承；缺省键即继承。
- 资源缺失走 fallback 链：字体按 `resource/local → builtin → system`，图片按 `页面变体 → 全局变体 → 纯色`。
- 系统无障碍（fontScale、reduce motion、minTouch、对比度兜底）始终高于主题。

版本：

- v2 自动迁移为 v3 的“无排版/背景/组件状态”版本，视觉保持当前默认；`preset/mode/brand/style/components/layout/orders/pages` 按下表投影。
- v3 读取器接受 v2/v1；写入器默认 v3；可导出 v2 投影，必须列出丢失字段；丢失清单由导出器生成，附在伴随文件或编辑器提示中，不写入 v2 文档。
- 旧客户端拒绝 v3 并保留旧主题；新存储键 `applied_theme_v3` 保存活跃快照，`active_theme_id` 指向主题库条目；旧键继续保留。
- `catalogVersion` 或 `compatibility.minClient` 高于当前客户端时拒绝并提示升级；`requiredCapabilities` 缺一即拒绝，可选能力降级。跨端分享不得用 Android `versionCode` 判定 iOS/鸿蒙兼容性。

v2 投影映射：

| v2 字段 | v3 投影 | 丢失/说明 |
|---|---|---|
| `preset` | `basePreset`；`compact` 同时设 `density.mode=compact` 并应用 catalog `shape.compactReduction` | calm 对应 regular/无减量；显式 `style.rhythm`/`style.radius` 仍覆盖；13 项布局和场景顺序由 catalog 展开 |
| `mode` | `mode` | 无 |
| `brand` | `brand`，并派生 `palettes.light/dark.accent` | v3 保存后以 palettes 为准 |
| 全局 `style.radius` | `shape.base` | 角色圆角继续取 catalog 默认 |
| 全局 `style.rhythm` | `density.mode` | 无 |
| 全局 `style.accent` | `palettes.<mode>.accent` 与 `onAccent` | 其他色板角色由默认主题补齐 |
| 全局 `components.<role>.radius` | `components.<role>.radius` | 无 |
| 全局 `components.<role>.rhythm` | `components.<role>.density` | 无 |
| 全局 `components.<role>.accent` | `components.<role>.accent` | 无 |
| 全局 `layout/orders` | 顶层 `layout/orders` | 无 |
| 页面 `style.radius` | `pages.<page>.shape.base` | 无 |
| 页面 `style.rhythm` | `pages.<page>.density.mode` | 无 |
| 页面 `style.accent` | `pages.<page>.palette.<mode>.accent` | 无 |
| 页面 `components.<role>.radius/rhythm/accent` | `pages.<page>.components.<role>.radius/density/accent` | 无 |
| 页面 `layout/orders` | `pages.<page>.layout/orders` | 无 |
| v3 typography/background/surfaces/shadows/states/parts/motion | 无 v2 对应 | 导出时列明 |

迁移必须补三类向量：`compact` 用户升级后布局/顺序、默认间距和默认角色圆角（`roleRadius - 4`）不变；带页面或角色 accent 的主题升级后强调色不变；显式 `style.radius`/`style.rhythm` 覆盖 preset 默认值。向量写入 `theme-cases.json`，两端 codec 必须给出同一结果。

## 6. 主题包与资产

### 6.1 字体库

- 字体源命名：
  - `system`：平台默认字体。
  - `systemMono`：平台默认等宽字体。
  - `builtin:<id>`：随应用打包的字体，构建时复制到两端，字节/哈希一致。
  - `resource:<id>`：主题包内资源，按 `resources[]` 的 SHA-256 定位，导出时必须打包。
  - `local:<sha256>`：仅本机字体库，不随主题包导出；导入到另一台设备时提示缺失并回退系统字体，或由用户选择“打包进主题”。

字体库是独立于主题包的本地能力：

- 用户导入 TTF/OTF → 字体库；主题只引用字体 ID/哈希。
- 字体条目记录名称、家族、字重、覆盖范围（Latin/CJK）、许可证、SHA-256、字节数。
- 删除字体前检查被哪些主题引用；被引用时提示，允许主题回退系统字体。
- 内置字体仅使用 OFL/Apache 等可再分发字体，并写入第三方声明。

### 6.2 主题包

`.qhtheme` = ZIP，扩展名 `.qhtheme`，MIME `application/zip`：

```text
my-theme.qhtheme
├── theme.json
├── assets/
│   ├── fonts/<sha256>.ttf
│   ├── images/<sha256>.webp
│   └── preview.webp
├── LICENSE
└── NOTICE
```

- 导入接受 `.qhtheme`、`.json`（无资源主题）和剪贴板 JSON；文件选择器同时接受 `application/zip`、`application/json` 与 `application/octet-stream`，按魔数/内容识别。剪贴板只接受 v3 JSON（无资源），走同一 codec 和预览，不支持的资源引用直接拒绝。
- 接收侧：Android 注册 `VIEW` intent filter（`content/file`、MIME `application/zip`、扩展名 `.qhtheme`）和 `SEND`，导出用 `FileProvider` 生成 `content://`；鸿蒙注册 `skills` 的 `viewData/sendData` Want；iOS 预留 `UTType` + `fileImporter`/`onOpenURL`（§17.2）。从聊天、文件管理器或“用清辉清单打开”进入统一导入预览页，保留来源应用和返回。
- 导入预览列出作者、版本、许可、资源清单、实际包大小、壁纸来源和“保留两者/更新现有”选择；用户必须确认“我有权分享这些字体/图片”后才能保存含第三方资源的主题。
- 导入先解压到临时目录，校验后原子写入主题库；失败清理，不覆盖现有主题。
- 导出只打包被引用的 `resource:<id>` 资源；`local:<sha256>` 字体默认不打包，导出时提示“该字体仅本机可用，是否打包进主题”，用户确认后才复制到 `resources[]`。重新计算哈希；不写设备路径、账号。含壁纸的主题分享前单独确认“将分享这张图片”。
- 导入预览显示缺失的字体/图片引用，允许“使用回退”或“取消导入”；不把缺失资源静默写成成功。
- 字体/图片选择：系统照片选择器/文件选择器；剥离 EXIF；导入时显示最终包大小。
- 图片导入时生成展示尺寸和预模糊缓存；原始文件保留用于重新裁剪。
- 主题分享使用系统分享面板；默认只分享主题包，不上传。

## 7. 存储、备份与同步

### 7.1 本地

- 独立主题库，不进任务数据库（iOS 映射见 §17.2）：
  - Android：`qinghui_themes.db`（themes / theme_revisions / theme_assets）。
  - Harmony：独立 RelationalStore，同表结构。
- 资源目录：应用沙箱 `files/themes/<themeId>/<sha256>.<ext>`。
- 活跃主题：Preferences/DataStore `active_theme_id`、`active_revision`、`last_good_theme_id`；同时保存一份 applied snapshot。`active_theme_id` 可指向库条目，也可指向 `detached:<snapshotId>`：删除使用中主题后转为游离快照，当前外观不变，并提供“保存为我的主题”。
- 提交顺序：资源写入临时文件并校验 → 原子 rename 到资源目录 → 数据库事务写 revision → 最后切换 DataStore 指针。启动时以指针为准核对 DB/资源，清理未引用孤儿；不允许先切指针后写资源。
- 主题首页/库/编辑器/导入预览固定使用安全外观 `builtin:default`，并始终提供“恢复默认外观”入口；即使当前主题损坏或不可读，用户也能进入修复，不会被困在坏外观里。
- 内置主题不写库：`tokens.json` 是默认值唯一源；`design/themes/<id>/theme.json` 是内置/样例覆盖层，只写差异，构建时生成两端资源和 `builtin:*` ID。`builtin:default` 必须始终存在，作为启动/恢复兜底。用户编辑内置主题时先复制为“我的主题”，不直接修改内置条目。

### 7.2 备份与同步

- 任务备份/S3/HTTP 同步不包含主题库；主题迁移通过 `.qhtheme` 文件。
- 提供“导出全部主题”为一个 ZIP，供用户自行迁移。
- 账号云同步不在本轮；如未来要做，另立 `/v1/themes`，按账号/工作区隔离，带 revision/tombstone。
- Android `allowBackup=true` 且无排除规则；决定：在 `dataExtractionRules`/`fullBackupContent` 中排除 `qinghui_themes.db` 与 `files/themes/`，只保留小体积的 `applied_theme_v3` 快照，确保恢复后外观可用、主题库通过 `.qhtheme` 重新导入。快照保存完整 v3 文档减去二进制资源，保留 background/surfaces/components/pages；字体/图片引用保留 `resource:<id>` 并标记缺失，恢复时回退系统字体/纯色并提示重新导入原包。此决定写入交付记录。
- 鸿蒙随应用沙箱备份策略执行；若系统备份会带入大资源，按同一原则排除主题库目录，只保留 applied snapshot。
- 当前 `AndroidManifest.xml` 仍是 `allowBackup=true` 且无排除规则；W2 必须真正加入 `dataExtractionRules`/`fullBackupContent` 并加测试，文档决定不等于已实现。

### 7.3 回滚

- `theme_revisions` 保留最近 20 个版本；应用是原子指针切换。
- 启动时 active 主题损坏/迁移失败：回退 `last_good_theme_id` 或 `builtin:default`，提示可恢复，不删除原主题。
- 删除主题先软删；无 active/revision 引用后清理资源；删除使用中主题转 detached snapshot（§7.1）。
- 资源按 SHA-256 去重，跨主题/跨 revision 共享同一份文件；每主题预算 128 MiB、全局 1 GiB，达到 80% 提示，超出阻塞新导入并给出清理入口；自动清理无引用的 revision 和孤儿资源。
- 主题库列表显示“主题占用/全局占用”，并提供“清理旧版本”。

## 8. Android 实现

### 8.1 模块

```text
app/src/main/java/com/qinghui/tasks/theme/
  ThemeDocument.kt / ThemeCodec.kt / ThemeMigration.kt
  ThemeResolver.kt / ResolvedTheme.kt
  ThemeDatabase.kt / ThemeStore.kt / ThemeAssetStore.kt / ThemePackage.kt
  ThemeHomeScreen.kt / ThemeLibraryScreen.kt / ThemeEditorScreen.kt / ThemePreview.kt
  editors/ThemeColorEditor.kt / ThemeTypographyEditor.kt / ThemeBackgroundEditor.kt
          ThemeSurfaceEditor.kt / ThemeComponentEditor.kt / ThemePageEditor.kt
          ThemeDensityEditor.kt / ThemeMotionEditor.kt / ThemeAdvancedEditor.kt
app/src/main/java/com/qinghui/tasks/design/
  QhSurface.kt / QhText.kt / QhColorPicker.kt / QhGradientEditor.kt
  QhImageCrop.kt / QhFontPicker.kt / QhSlider.kt
```

### 8.2 渲染

- `QhThemeResolver` 一次性解析主题，按页面缓存；`CompositionLocal` 下发 `ResolvedTheme`。
- `DesignSystem.kt`：MaterialTheme 的 colorScheme/typography/shapes 由 ResolvedTheme 构建；`QhAppearancePage` 提供页面级 colorScheme/typography/background/surface。
- 页面根 `Scaffold(containerColor = Canvas)` 改为透明/半透明；`QhThemeBackground` 在根 Box 绘制背景。
- 统一 `QhSurface`：fill/border/shadow/alpha/clip；替换 78 处 `Surface` 与 11 处 `QhSheetSurface`。API 契约必须保留 `clickable/focusable/semantics/onClick/elevation/testTag`，迁移时逐调用点核对交互语义并补 Compose 交互测试，不能只换背景。
- W6 验收表逐项列出 48 个组件（当前约 24 组名称）及迁移状态，未列出的组件不得算完成。
- 统一 `QhText`：读取文字角色；替换 65 处裸 fontSize、15 处裸 lineHeight、Markdown mono。
- 组件迁移：QhButtons、QhChip、QhSelection、QhTaskCheckbox、QhInput、QhTaskRow、QhSettings、QhFeedback、QhMenu、QhDialogs、QhTopAppBar、QhBottomBar、QhDrawer、QhMatrixQuadrant、QhCalendar*、QhPickers、QhProgress、QhSegmented、Agent*。
- 背景模糊：默认使用预模糊资产 + 半透明表面；API 31+ 的实时跨窗口模糊作为增强，验证后启用。
- 系统栏：按顶部/底部背景采样设置图标明暗。系统启动画面（Android starting window / iOS LaunchScreen）在进程启动前由系统绘制，不可主题化；如需品牌启动页，只做应用内 splash，并定义与系统启动页的衔接和深浅色回退，不承诺改变系统冷启动底色。
- 小组件：消费投影快照（纯色/渐变/居中裁剪图/圆角/间距），不支持字体族/实时模糊。

### 8.3 模糊与窗口能力矩阵

| 表面 | Android 26–30 | Android 31+ | HarmonyOS | iOS（预留） | 基线降级 |
|---|---|---|---|---|---|
| 页面背景/壁纸 | 预模糊资产 | 预模糊资产，实时模糊仅增强 | 预模糊资产 | 预模糊资产 | 预模糊图 + overlay alpha ≥0.20 |
| 页面内表面/卡片 | 无实时模糊 | RenderEffect/内容快照可用则增强 | `backgroundBlurStyle` 可用则增强 | `Material`/`UIVisualEffectView` 系统档位 | 半透明 alpha ≥0.72 |
| Dialog/Popup/菜单 | 不模糊 | 独立窗口默认不模糊，设备支持才增强 | 弹层 `backgroundBlurStyle` 增强 | sheet/popover 系统材质档位 | elevated 不透明或 alpha ≥0.92 |
| 桌面小组件 | 不支持 | 不支持 | 不支持 | WidgetKit 不支持任意背景模糊 | 纯色/渐变/裁剪图 |
| 通知 | 不支持 | 不支持 | 不支持 | 不支持 | accent 色（逐通知，未设备验证） |

- `backdropBlur` 只接受档位 `none/8/16/24/40`，各端映射到最近档；不承诺连续半径，也不承诺三端像素级相同。Android 31+ 的页面内模糊使用内容快照/RenderEffect；Dialog/Popup 跨窗口模糊未验证，不纳入验收。
- 编辑器按当前设备/窗口能力显示“可用/档位/降级”，预览必须渲染降级结果，不能让作者以为模糊在所有弹层生效。
- Harmony 的 `backgroundBlurStyle`、iOS 的 `Material` 都只作用于同窗口组件；弹层窗口按实际能力降级。

### 8.4 字体

- `QhFontRepository`：内置 `res/font`/assets，导入文件复制到沙箱，校验 TTF/OTF 魔数、大小、哈希、可解析性、CJK 覆盖。
- Compose `Font(file)` / `Font(R.font.x)`；缓存 `FontFamily`；只加载被引用的字族。
- 缺字体/缺字回退：主题 fallback 链→系统字体；编辑器提示缺字。
- 小组件/通知保持系统字体，明确列为平台限制。

## 9. HarmonyOS 实现

### 9.1 模块

```text
harmony/entry/src/main/ets/theme/
  ThemeDocument.ets / ThemeCodec.ets / ThemeResolver.ets
  ThemeStore.ets / ThemeAssetStore.ets / ThemePackage.ets
  ThemeTypography.ets / ThemeSurface.ets / ThemeMotion.ets
harmony/entry/src/main/ets/pages/
  ThemeHomePage.ets / ThemeLibraryPage.ets / ThemeEditorPage.ets
harmony/entry/src/main/ets/components/
  QhThemeScope.ets / QhSurface.ets / QhText.ets / QhColorPicker.ets
  QhGradientEditor.ets / QhImageCrop.ets / QhFontPicker.ets / QhSlider.ets
```

### 9.2 渲染

- `setQhTheme(resolved)` 更新 `@ObservedV2` 快照并清页面缓存；`qhTheme(page)` 提供颜色/排版/表面/密度/动效。
- `QhColors` 接受完整色板；`QhType` 改为 `qhType(role)` 解析器；`QhSpacing/QhRadius/QhMotion` 改为运行时值。
- 页面根 `Stack` 增加 `QhThemeBackground`；`NavDestination`/页面根改透明/半透明。
- 统一 `QhSurface`：背景/边框/阴影/模糊/裁剪；替换 105 处自绘表面。
- 统一 `QhText`：替换 505 处 `QhType` fontSize、106 处 lineHeight，补 `.fontFamily/.letterSpacing/.fontWeight`；覆盖 Text/Span/TextInput/TextArea/Search/Button/RichEditor。
- 字体：`text.FontCollection.getGlobalInstance().loadFontSync(alias, $rawfile/ file://)`；主题切换 `unloadFontSync`；缺字回退链。
- **API spike（W4 前置，1–2 agent-days）**：在真实 ArkUI 组件上验证 `loadFontSync` 是否作用于 Text/Span/TextInput/Button、`unloadFontSync` 是否释放、CJK 字形是否可用、retained 页面是否刷新；若 `FontCollection` 不作用于 ArkUI，退到 `@ohos.font.registerFont`/字体族名映射方案。未验证前，字体能力不计入可交付。
- 系统栏：改为全屏窗口布局，让背景层画到系统栏下；`QhSystemBarScrim` 改为采样/透明/模态叠加。否则渐变/图片顶栏无法实现。
- 全屏迁移影响：`Index` 根、所有 `NavDestination` 顶部、`QhTopAppBar/QhBottomBar`、抽屉/弹层/对话框、启动页都要逐页核对刘海、状态栏、导航栏和模态遮罩；现有 `QhSystemBarScrim` 的颜色 API 改为采样/透明双模式，回归清单进 W9。
- 小组件：`TaskFormAppearance` 扩展投影颜色/渐变/裁剪图；字体族保持系统；边框/阴影按 Form Kit 能力降级。
- 弹层：`QhMenu`/`QhFormHost`/`QhContentDialog`/`QhDialogWindow` 使用 elevated 表面；`backdropBlur` 仅作为增强，半透明表面为基线。

### 9.3 页面作用域

- 现有 `QhAppearanceScope` 只传页面名字符串；升级为提供完整 `ResolvedThemePage`。
- 清理 87 处 `qhRole('literalPage', ...)`，默认使用当前 `appearancePage`；固定页面例外登记到 catalog。
- Agent 页面接入 card/row/chip/sheet/dialog/input 角色，通过 `assistant` 页面覆盖，不新增角色。

## 10. 编辑器

### 10.1 信息架构

- 新增页面必须登记：`themeHome`、`themeLibrary`、`themeEditor`、`themePreview` 加入 `design/layout-v2.json` 的 pages/scenes、`design/parity/presentations.json`、`design/parity/actions.json` 与 `docs/ui/PAGE_CATALOG.md`；作为 `appearance` 的子页/覆盖层，登记进入/返回/焦点/滚动契约。catalog 分开 `themeablePages`（25）与 `registeredPages`（25+4）；主题管理页标记 `themeable:false`、`safeAppearance:true`，由生成器和计数测试读取同一标记。
- 主题首页：当前主题、本机显示、我的主题、内置主题、导入。
- 两条路径：默认进入“快速自定义”（基底主题、强调色、字体、背景、密度五步，实时预览）；“完整编辑”是二级入口，进入全部分区。两条路径共享同一份 v3 草稿，不产生简化格式。
- 内置字体目录：`system`、`systemMono` 加 1–2 套 OFL 字体（衬线/等宽），列出许可、体积、覆盖范围；不内置 CJK 字体，导入 CJK 时提示体积与子集化建议。
- 编辑器：概览、颜色、字体、背景、表面、形状与密度、组件、页面、动效、高级 JSON。
- 每个分区：作用范围（全局/页面/角色）、继承状态、真实样张、恢复继承；完整编辑器支持搜索角色/页面、分组筛选、批量恢复继承和“恢复全局默认”。
- 预览：全屏真实页面、场景选择、浅/深、200%、弹层/滚动状态；应用前展示小组件/通知的实际投影。
- 高级 JSON：完整文档、格式化、校验、导入导出、v2 投影。

### 10.2 控件

- 颜色：色板/取色器/十六进制；推荐值；对比度徽标；一键修复。
- 字体：字体库/导入/fallback；角色表；样张；缺字提示。
- 背景：类型、渐变 stops、图片选择/裁剪/焦点、模糊/透明度/暗化；每页。
- 表面：五个表面层（canvas/surface/controlSurface/elevated/scrim）、alpha/blur/border/shadow、样张。
- 组件：8 组角色（导航/操作/输入/内容/浮层/日历/矩阵看板/小组件）；base+状态；parts。
- 图标：只调整尺寸和颜色，放在组件/页面分区；不开放描边、变体或第三方图标包。
- 页面：25 页覆盖摘要、页面预览、恢复继承。
- 动效：预设 + 细调；reduce motion 固定。
- 校验：对比度、可辨识度、缺字、图片大小、触控 48、模糊能力、包大小；每项标 `block/warn`，严重项应用前阻断并给出修复动作。

### 10.3 CSS 变量导入助手

为 Obsidian/Typora 用户提供“调色板导入”，不是完整 CSS 兼容层：

- 只解析 `:root`、`.theme-light`、`.theme-dark` 中的声明。
- 白名单映射：`--background-primary → surface`、`--background-secondary/--bg-color → canvas`、`--text-normal/--text-color → ink`、`--text-muted → muted`、`--interactive-accent/--color-accent/--primary-color → accent`、`--text-on-accent → onAccent`、`--background-modifier-border/--window-border → line`、`--color-red/green/yellow/purple → danger/success/warning/info`、`--font-text-size → typography.scale`、`--radius-* → shape.scale`。
- 拒绝选择器、嵌套规则、`@`、`url(`、`!important`、`calc()`、`color-mix()`、远程资源。
- 导入后生成草稿并显示“映射前/后”和未识别变量列表；用户确认后应用。
- 明确命名为“从 CSS 导入调色板”，不承诺完整主题迁移。该助手是可选作者工具，不纳入 W0–W11 的 v1 验收；如果要做，放在 W10 之后并单独估时。

### 10.4 状态与返回

| 场景 | 空 | 加载 | 错误 | 部分可用 |
|---|---|---|---|---|
| 主题库 | 无自建主题，内置仍显示，提供新建/导入 | 本地索引 >200ms 才显示骨架 | 整库不可读：重试/导出原始数据 | 单个主题损坏：单行提示查看/删除，不拖垮整页 |
| 字体库 | 无导入字体，显示内置/系统 | 解析/注册中 | 字体损坏/缺字：单条提示、回退系统 | 部分字体不可用，主题仍可应用 |
| 编辑器 | 新建主题 | 保存/应用 loading | 解析/校验/资源错误内联显示，保留上一份有效草稿 | 缺字体/缺图：降级预览并标记 |
| 预览 | 默认场景 | 本地挂载不显示 spinner | 渲染失败：文字兜底 + 错误详情 | 场景无专用样张时用通用分组预览并说明 |
| 导入 | 无文件/无粘贴 | 校验/解压/哈希校验，>300ms 显示进度，可取消 | 版本/大小/格式/资源/哈希错误 | 已知旧版本迁移：列出丢失字段，保存为 v3；未知版本/未知键拒绝 |
| 应用 | — | 指针切换，写入中拦截返回 | 资源缺失/校验失败：保留旧主题 | 能力降级：提示小组件/模糊/字体限制 |
| 分享 | 无分享目标 | 准备文件 | 失败回退剪贴板 | — |

- 导入/导出/应用/字体加载统一状态机：`idle → validating → working → success/error/canceled`；可取消操作取消后保留原主题和草稿，不产生半写入。
- 已应用后发现缺字体/缺图：Snackbar 提示“主题缺少 X，已回退系统字体/纯色”，主题首页显示“修复资源”，保留原包供导出。
- 存储不足：显示所需/可用空间，阻塞导入并给出清理旧版本入口；不得部分应用。
- 哈希不匹配/文件损坏：拒绝导入，保留现有主题，提供“导出原始文件”用于诊断。
- 同 ID 导入：默认“保留两者”，生成新 ID 与“名称 (2)”；仅当同作者、同 ID 且 `meta.revision` 更高时提供“更新现有”，先显示变更摘要，不静默覆盖。
- 主题更新：主题卡显示“可更新”，导入更新保留旧 revision 供回滚；本轮不做在线更新检查。
- 草稿自动保存到主题库；未应用更改在返回时确认“已保存草稿，尚未应用”。
- 预览层返回先回编辑器，保留 section/滚动/焦点。
- 应用写入中拦截返回；应用完成显示“已应用”+撤销。
- 删除使用中主题只删库条目，当前外观转为 detached snapshot，提供“保存为我的主题”和撤销。
- 主题损坏/不兼容：启动提示，回退 `last_good`/`builtin:default`，保留原主题供导出；主题管理页固定安全外观。

## 11. 页面级主题

当前 25 个 `themeablePages`（数量由 catalog 生成，不在文档写死）；主题首页/库/编辑器/预览作为 `appearance` 的推入子页登记到 `registeredPages`，标记 `themeable:false`、`safeAppearance:true`，不参与用户主题覆盖计数：

任务编辑、普通清单、日历、今天、矩阵、全局搜索、清单管理、外观设置、收集箱、未来七天、安排今天、每周回顾、清单模板、已完成、最近删除、设置、同步与备份、账号与服务器、S3 与备份、同步冲突、订阅与只读日程、侧边栏、控件状态、桌面小组件、助手。

每个页面可覆盖：

- `palette`（局部颜色）
- `typography`（局部字体/字号）
- `background`（每页壁纸/渐变）
- `surfaces`（局部表面）
- `shadows`（局部阴影 token）
- `components`（局部角色样式）
- `icons`（局部图标风格）
- `density`/`shape`/`motion`
- `layout`/`orders`（现有）

约束：

- 页面必须属于 catalog；场景必须映射到页面；orders 必须完整排列。
- 业务顺序、无障碍顺序、固定操作不可改。
- 页面覆盖显示“继承 · 当前有效值”，不得出现空值歧义。

## 12. 系统表面

| 表面 | 主题能影响 | 不能影响 |
|---|---|---|
| 状态栏/导航栏 | Android 背景、图标明暗；Harmony 全屏布局 + 采样；iOS 按页面明暗设置 `preferredColorScheme`，不能任意着色 | 系统图标形状/位置 |
| 启动页 | 应用内 splash 可选使用主题色 | 系统冷启动画面不可主题化；Android starting window / iOS LaunchScreen 保持静态 |
| 桌面小组件 | 颜色、渐变、居中裁剪图、圆角、间距 | 字体族、实时模糊 |
| 通知 | Android 逐通知 `setColor`（未设备验证）；Harmony 基本无主题色 | channel 级颜色、系统通知布局 |
| Markdown/助手 | 字体、颜色、代码字体、背景 | 远程资源 |
| 文件选择/分享/键盘/权限 | 无 | 平台原生 |

降级规则必须双端一致，并在编辑器提示。应用前展示小组件/通知的实际投影预览，避免用户以为全量生效；未设备验证的能力（通知色、实时模糊）在预览中标注“待验证”。

## 13. 安全、性能、无障碍

### 13.1 安全

- 主题包是不可信输入：限制大小/条目/深度；拒绝路径穿越、符号链接、zip bomb、加密条目。
- 资源校验魔数/尺寸/哈希；图片剥离 EXIF；字体限制 TTF/OTF。
- 禁止远程 URL、脚本、HTML、SVG、遥测。
- 导入失败不覆盖现有主题；临时目录清理。

### 13.2 性能

- 解析一次、按页缓存；主题切换原子。
- 背景只保留当前明/暗一张；按视图尺寸解码；预模糊缓存；禁止 per-item blur。
- 字体首屏预热，按需加载；限制字体库数量/总量。
- 主题切换不重建 retained 页面树；只重读 token。
- 可测目标（W10 实测校准）：资源已缓存时应用 p95 ≤300ms；冷启动主题解析 ≤100ms；单字体族异步加载 ≤300ms 且不阻塞首屏；预模糊生成 ≤800ms（后台可取消）；壁纸解码位图 ≤1.5× 屏幕 ARGB 尺寸；主题库 100 套列表滚动不掉帧；切换不重建 retained 页面。
- 超标降级顺序：关闭实时模糊 → 降低预览/缩略图分辨率 → 延迟非首屏字体 → 提示用户清理大资源；不得牺牲对比度和触控尺寸。

### 13.3 无障碍

- 正文 4.5:1、UI/焦点 3:1；图片背景按最坏情况 + 遮罩计算。正文对比度、UI 对比度、矩阵 CVD/ΔE、触控 48dp、正文 12sp/标签 10sp 是硬阻断（block）；装饰性颜色和非正文对比度是警告（warn）。每项在 catalog 标 `block/warn`，codec、编辑器和测试读取同一标记。
- 200% 系统字号 + 主题字号叠加必须布局不裁剪；系统 fontScale > 1 时最终倍率不得低于系统设置。
- 正文类角色（bodyLarge/bodyMedium/bodySmall）有效字号不得低于 12sp，标签类不得低于 10sp；视觉控件不小于 16dp，交互命中区始终 ≥48dp。
- 颜色不是唯一状态表达；矩阵/优先级保留文字/图标。
- TalkBack 顺序不变；编辑器控件有名称/当前值/继承状态。

## 14. 测试与门禁

- 共享：v3 schema、8 套样例解析、v2/v1 迁移、`compatibility` 平台键、重复键拒绝、继承、状态优先级、表面/组件优先级、v3→v2 投影、资源安全、对比度/CVD/辨识度、有效字号、原子提交与崩溃恢复、detached snapshot、compact 与页面/角色 accent 迁移。
- Android：`testDebugUnitTest`、`lintDebug`、`assembleDebug`；codec/resolver/字体/背景/组件状态/主题库单测；Compose 交互/截图。
- Harmony：`hvigorw test`、`assembleHap`；Hypium 解析/迁移/字体/背景/组件状态。
- 双端金标：浅/深、100%/200%、手机/平板、关键页面/弹层/组件状态；截图只放本地/外部制品。
- 主题包安全测试：zip-slip、超大资源、损坏字体/图片、哈希不匹配、未知版本。
- 设备验收仅在用户当轮明确要求时执行；否则记录“未做设备验收”。

## 15. 施工工作流与估时

功能范围不裁剪；以下工作流全部属于同一完整主题系统，按依赖并行推进。

| 工作流 | 产出 | AI 并行估时 |
|---|---|---:|
| W0 共享契约 | v3 schema、catalog、shadows、语义色 `tokens.json`、8 套可执行样例、用例、生成器、`control-policy`/`behavior-vectors`、页面/组件目录登记、iOS 平台映射与能力矩阵 | 5–7 agent-days |
| W1 解析/迁移 | v2/v1→v3、严格校验、继承、v2 投影 | 3–4 |
| W2 主题库/资产 | 独立 DB、资源目录、`.qhtheme`、哈希/安全、回滚、FileProvider/intent、配额/GC、ZIP 选型（含 iOS 预留） | 4–6 |
| W3 渲染核心 | 色板/排版/形状/密度/动效/组件状态解析 | 4–6 |
| W4a 字体 Android | 字体库、导入、注册、fallback、有效字号、Android 排版迁移 | 4–5 |
| W4b 字体 Harmony | API spike、字体库、646 处 `QhType`/505 处 `fontSize`/106 处 `lineHeight` 迁移 | 6–8 |
| W5 背景/表面 | 页面背景宿主、渐变/图片、预模糊、表面材质、系统栏/启动页 | 5–7 |
| W6a 组件迁移 Android | `QhSurface/QhText`、28 角色、状态/parts、交互语义 | 7–9 |
| W6b 组件迁移 Harmony | `QhSurface/QhText`、185 处表面/191 处角色、状态/parts | 9–12 |
| W7a 编辑器壳/库/预览 | 首页、画廊、编辑器壳、真实预览、草稿/应用/撤销 | 4–5 |
| W7b 编辑器公共控件 | 取色器、渐变、图片裁剪、字体选择、滑块 | 4–5 |
| W7c 分区编辑器 | 颜色/字体/背景/表面/组件/页面/动效/高级 JSON | 5–7 |
| W8 页面/布局/动效 | 25 页覆盖、13 布局、39 场景、动效 | 3–5 |
| W9 系统边缘 | 启动页、系统栏、小组件、通知、Markdown/助手 | 3–4 |
| W10 测试/金标/文档 | 双端 vector、浅深/200%、组件状态、安全/性能、金标生成与比对 | 8–11 |
| W11 评审/集成/返工 | 只读评审、集成、P0/P1 修复、视觉打磨 | 5–7 |

合计约 **80–110 agent-days**。关键路径是 W0 → W1/W3 → W6 → W7/W8 → W10/W11；按 5–7 个隔离子 agent、按文件域切分并行，含评审、双端金标和一轮返工约 **5–7 周**。**该 5–7 周以用户当轮授权 5–7 个隔离实现 Agent 并行为前提**；按仓库默认“单一实现负责人”串行，约 **16–22 周**，实际排期以当轮授权为准。设备验收仍只在用户当轮明确要求时执行，不包含在这个估算里。这个估算针对 AI 并行协作，不是人类串行的 160–220 人日；范围不裁剪，视觉打磨计入 W10/W11。iOS 本轮不进入交付估算，只含 W0 的平台中立前置。

## 16. 风险与未验证

- 鸿蒙没有全局字体 API：646 处 `QhType`/505 处 `fontSize`/106 处 `lineHeight` 迁移是最大工程量；静态 `QhType` 不会刷新，必须换 `qhType` 解析器；`loadFontSync` 是否作用于 ArkUI 组件需 W4 spike。
- 跨端兼容不能用 Android `versionCode` 判定；`compatibility.minClient` 与 `requiredCapabilities` 必须按平台读取，否则跨设备分享会被误拒。
- 表面层与组件字段可能双重定义；优先级必须固定为“状态 > 页面组件 > 全局组件 > 引用表面 > 角色默认”，否则三端解析分叉。
- 图标描边/线性填充在现有 ImageVector/SVG 资源上是构建期属性，v3 不提供运行时改写；主题只调尺寸/颜色，避免样例门禁失败。
- `backdropBlur` 只接受档位、阴影不提供 spread；连续半径在 Android/鸿蒙/iOS 都不可移植，玻璃主题必须按 §8.3 降级。
- iOS 未交付：现在只做 schema 中立、平台映射、共享用例；Qh* SwiftUI、字体注册、WidgetKit、导入导出、金标/VoiceOver 都在 iOS 阶段。
- 双端密度基线已不一致，必须先统一角色盒子，否则密度主题两端不同。
- Android 弹层跨窗口模糊受限；API 26–30 无实时模糊；鸿蒙系统栏需改全屏布局；ArkUI 阴影/模糊未在仓库验证。按 §8.3 矩阵降级，实时模糊不作为基线。
- CJK 字体体积、图片内存、全屏壁纸滚动性能、小组件/Form Kit 限制；主题存储按 §7.3 配额与去重控制。
- 旧客户端拒绝 v3；必须保留 v2 投影和旧存储键。
- Android `allowBackup=true` 且无排除规则；已决定排除主题库/资源，只备份 applied snapshot（§7.2）。
- 语义色可改后，矩阵/优先级可辨识性依赖 CVD/ΔE 校验和真实组件预览；编辑器必须阻塞或二次确认。
- 主题管理页自身固定安全外观；坏主题不能把用户锁在不可用的设置页里。
- 通知 `setColor`、Android 31+ 弹层模糊、鸿蒙字体/模糊 API 均未设备验证，交付记录必须标“未验证”。
- 未做设备验收；本设计未改代码。

## 17. iOS 适配（非交付）

iOS 本轮不交付；本节只定义未来接入时必须保持的契约，避免 W0 为 Android/鸿蒙做的决定在 iOS 返工。现状：`ios/QinghuiTasks` 是 SwiftUI 客户端，主界面仍使用 `List`、`TabView` 和 SF Symbols，没有 Qh* SwiftUI 组件层；在补齐前不得声称 iOS 支持主题或与 Android/鸿蒙一致。

### 17.1 现在就做（防返工，成本低）

- schema 中立：使用 `compatibility.minClient`，共享 schema 不出现 Android 存储键、`versionCode` 或平台路径；共享 JSON/`theme-cases.json` 平台无关。
- 平台映射：在文档和 catalog 中登记逻辑 ThemeStore（themes/revisions/assets）、资源目录、active pointer、备份排除、App Group、导入导出和 ZIP 选型。
- 能力矩阵：iOS 列至少标 `supported/tiered/unsupported`；`backdropBlur` 只用档位，阴影不含 spread，排版/图标/Widget/通知/启动页写清降级。
- 图标：同一套 SVG/PDF 资源集，不用 SF Symbols 替代产品图标；分类 emoji 仍由用户内容决定。
- 不生成 Swift 代码：iOS 阶段消费同一 JSON 和 cases；Swift 生成目标以后再评估，避免现在多一套生成物。

### 17.2 平台映射

| 逻辑能力 | Android | HarmonyOS | iOS（预留） |
|---|---|---|---|
| 主题库 | `qinghui_themes.db` | 独立 RelationalStore | SQLite/GRDB，同表结构 |
| 资源目录 | `files/themes/<id>/<sha>.<ext>` | 应用沙箱目录 | `Application Support/themes/<id>/...`，`isExcludedFromBackup` |
| 活跃指针 | DataStore `applied_theme_v3` | Preferences | UserDefaults + App Group |
| 备份 | 排除主题库/资源，只留快照 | 按系统备份策略排除大资源 | 排除资源目录，只留快照 |
| 导入/接收 | `VIEW` intent + FileProvider | `viewData/sendData` Want | `UTType` + `fileImporter`/`onOpenURL` |
| 导出/分享 | FileProvider + 系统分享 | 系统分享 | `ShareLink`/`UIDocumentPicker` |
| 包格式 | ZIP | ZIP | ZIP（ZIPFoundation 或自写只读解析器） |
| 字体 | `Font(file)`/`res/font` | `FontCollection.loadFontSync` | `CTFontManagerRegisterFontsForURL` + `Font.custom` |
| 组件 | Qh* Compose | Qh* ArkUI | Qh* SwiftUI（待建） |
| 桌面小组件 | 桌面小组件投影 | Form Kit | WidgetKit + App Group 快照 |
| 通知 | 逐通知 `setColor` | 基本无主题色 | 无主题色 |
| 启动页 | 系统 starting window 不可主题化 | 系统启动页不可主题化 | LaunchScreen 静态，不可主题化 |

### 17.3 iOS 限制与降级

- 排版：`Font.custom` 支持自定义字体；Dynamic Type 用 `UIFontMetrics`/`relativeTo`；精确行高、段距、OpenType 特性需要 `UIFont`/`AttributedString`/TextKit，`paragraphSpacing` 只用于 Markdown/说明文块；`ch` 需按 `0` 的 advance 测量。
- 表面：`Color`/`LinearGradient`/`Image` 可表达颜色、渐变、壁纸；`.shadow` 支持 x/y/blur/color，不支持 spread；`backdropBlur` 映射到 `Material`/`UIVisualEffectView` 系统档位，`.blur` 模糊自身内容而不是背后内容。
- 图标：使用打包的 SVG/PDF 资源；SF Symbols 不作为产品图标替代；图标尺寸/颜色走同一角色。
- 字体：`CTFontManagerRegisterFontsForURL` 注册，扩展进程需单独打包/注册；CJK 字体体积与内存按同一配额。
- 文件：iOS 没有原生 ZIP 容器 API；W2 选 ZIPFoundation 或最小只读解析器，并复用 zip-slip/zip bomb/重复条目校验；导入用 security-scoped URL。
- 小组件/通知：WidgetKit 内存和字体限制更严，不能任意背景模糊；通知没有主题色；主题快照通过 App Group 提供给小组件。
- 无障碍：VoiceOver、Dynamic Type、Reduce Motion、Increase Contrast 与两端同一 `block/warn` 规则；未做 iOS 金标/VoiceOver 前不得写“已一致”。

### 17.4 以后做

Qh* SwiftUI 组件层、主题首页/库/编辑器、字体库与导入 UI、`.qhtheme` 导入导出、WidgetKit/App Group 投影、iOS 金标、VoiceOver 和设备验收。以上完成前，iOS 保持非交付状态。

### 17.5 iOS 就绪清单

| 项目 | 状态 |
|---|---|
| v3 文档模型、资源引用、共享 cases、语义角色/页面 ID | 已就绪（概念/结构） |
| `compatibility` 平台键、能力声明 | 现在已补，iOS 阶段接 `minClient.ios` |
| 存储/资源目录/备份排除/App Group | 现在写契约，iOS 阶段实现 |
| 导入/导出/分享/UTType/ZIP 选型 | 现在选型，iOS 阶段实现 |
| 能力矩阵（模糊/阴影/排版/图标/Widget/通知/启动页） | 现在加 iOS 列，iOS 阶段实测 |
| 图标资源管线（同一 SVG，不用 SF Symbols） | 现在定规则，iOS 阶段导出资源 |
| Qh* SwiftUI 组件、编辑器、字体库、Widget 投影、金标/VoiceOver | iOS 交付阶段再做 |

## 18. 附录

### 18.1 28 个控件角色

button、icon、fab、top、nav、heading、input、segment、chip、check、radio、toggle、card、row、menu、sheet、dialog、feedback、progress、empty、date、time、event、quadrant、column、drawer、widget、line。

### 18.2 39 个场景

见 `design/layout-v2.json`；场景映射到 25 个页面，区块顺序必须完整排列。

### 18.3 内置主题方向

纸张、暗夜 OLED、玻璃、极简、杂志、终端、手帐、阅读友好。每套主题必须覆盖 light/dark，并作为 schema 的验收样例。

| 主题 | 主要非颜色能力 | 验证的 schema 组 |
|---|---|---|
| 纸张 | 衬线正文、1.7 行高、段距、宽页边距、纸张纹理、2dp 圆角、无阴影、0.9× 动效、图标尺寸 20 | typography / density / background / shape / motion / icons |
| 暗夜 OLED | 纯黑表面、边框替代阴影、紧凑密度、8dp 圆角、0.9× 动效、图标尺寸 22 | palettes / surfaces / density / shape / motion / icons |
| 玻璃 | 壁纸、20dp 模糊、0.6 卡片不透明度、0.2 暗化、20dp 圆角、柔和阴影、1.1× 动效、细字重 | background / surfaces / shadows / shape / typography / motion |
| 极简 | 系统 sans、紧凑字号层级、紧凑密度、0–4dp 圆角、发丝分隔线、无阴影、0.8× 动效、单色 tint | typography / density / shape / components / motion |
| 杂志 | 展示衬线标题、正文 sans、标题放大 1.25、60ch 行宽、24dp 页边距、细规则线、4dp 圆角 | typography / density / shape / components |
| 终端 | 全等宽字体、0.92× 字号、1.3 行高、0.5sp 字距、0 圆角、1dp 边框、扫描线纹理、瞬时动效 | typography / shape / background / motion |
| 手帐 | 圆体/圆角字体、舒适密度、16dp 圆角、柔和阴影、点阵纹理、1.2× 弹性动效 | typography / density / shape / background / components / motion |
| 阅读友好 | 高可读字体、1.12× 字号、1.7 行高、50–60ch 行宽、无壁纸/模糊、高对比、关闭动效、较大触控区 | typography / density / surfaces / components / motion |

这 8 套不是文字方向，而是 W0 的可执行验收物：每套一个 `design/themes/<id>/theme.json`、一份 `expected-resolved.json`。阶段门禁拆开：W0 只做解析/静态校验/期望解析结果；W3/W5/W6 做渲染；W10 做浅/深/200% 双端金标。`theme-cases.json` 锁定解析结果；每套至少包含全局样式和 2 个页面级覆盖（任务/日历），并覆盖 `shadows`、`border.style` 中至少一项。任何 schema 字段若无法让其中一套通过解析，W0 不通过；内置主题由 `tokens.json` 生成默认值、`design/themes/<id>/theme.json` 作为覆盖层与样例，并复用同一批样例作为验收基线。
