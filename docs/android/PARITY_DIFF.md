# Android / Harmony 页面差异审计

日期：2026-11-17

参考契约：

- 结构：`design/parity/ANATOMY.md`
- 组件：`design/parity/components.json`
- 截图协议：`design/parity/README.md`
- 功能：`docs/parity/FEATURES.md`
- 页面层基线：`docs/android/COMPONENTS.md`、`docs/android/PARITY_REFERENCE.md`

## 0. 证据与结论

并排图由 `tools/qh_parity_goldens.sh` 调用 `tools/parity_compare.py` 生成，
所有图像统一缩放到 390 宽。`-diff.png` 只用于定位变化区域，不能替代结构、
尺寸和状态判断。

| 页面 | Android 输入 | Harmony 输入 | 并排 / 热图 |
| --- | --- | --- | --- |
| Gallery 浅色 | `evidence/gallery-light.png` | Harmony `gallery-light-390.png` | `evidence/parity/gallery-light-compare*.png` |
| Gallery 深色 | `evidence/gallery-dark.png` | Harmony `gallery-dark-390.png` | `evidence/parity/gallery-dark-compare*.png` |
| 今天三段 | `evidence/pages/today-light.png` | Harmony `today-three-sections-390.png` | `evidence/parity/today-compare*.png` |
| 快速录入 | `evidence/pages/quick-add-light.png` | Harmony `quick-add-390.png` | `evidence/parity/quick-add-compare*.png` |
| 任务编辑器 | `evidence/pages/task-editor-top.png` | Harmony `task-editor-390.png` | `evidence/parity/task-editor-compare*.png` |
| 今天空态 | `evidence/pages/today-empty.png` | Harmony `today-empty-390.png` | `evidence/parity/empty-state-compare*.png` |
| 图标源 | `evidence/icons/qh-icons-overview.png` | `evidence/parity/harmony-qhglyph-coverage.png` | `evidence/parity/icons-compare*.png` |

结论：`P0` 5 项、`P1` 6 项、`P2` 4 项。Android 本轮自检修复了
`QhEmptyState` 页面绕过、按钮字号/加载宽度和任务行 Unicode 图标三处问题。
Harmony 工作树未修改。

Android 证据版本：

- 基线提交：`aa15178a083b7be6be22c39f95528b2f2b4997aa`（已合并 `main`
  `968a49b` 的共享 fixture）。
- 共享 fixture：`design/parity/fixtures.json v1`，
  SHA-256 `93a98969ba2a0bfc92227ec0fd756978e7d6f05560431f6057b6a6cda2291613`。
- debug 副本与共享文件字节一致；`QhGoldenSeedActivity` 通过
  `QhParityFixture` 读取 `app/src/debug/assets/qh_parity_fixtures.json`，
  不再包含手写任务。
- 本轮页面金标和并排图已按 fixture v1 重新生成。

审计时的 Harmony 只读快照：

- 快照 HEAD：`491f6e44aa2aa6c075fe78480eb4954719588853`。
- 工作树仍有未提交改动，且审计期间继续变化；因此页面结论以指定截图为输入，
 源码只用于解释差异，不把未截图的新实现算作已对齐。
- 指定的今天、快速录入、编辑器和空态截图时间戳仍在 `04:47–04:54`，
  早于 `design/parity/fixtures.json` 的 `06:02` 冻结时间；当前工作树虽有
  未提交的 `seed-parity-fixture.py`，但指定截图不是它生成的新版。
- 指定 `task-editor-390.png` 时间戳为 `04:49:15`，当前
  `TaskEditorPage.ets` 为 `05:37:47`，后者 SHA-256 为
  `ba13b4a42c299ed802931837a41f1c9ac96bac008adb1e01caa38e2f4e8f0e37`。
- 指定 `today-three-sections-390.png` 为 `04:54:08`，
  `QhTaskRow.ets` 为 `05:29:22`，后者 SHA-256 为
  `c57a4632f51ce9c900f5c9f00c8b30f96618f44ab28155e822fb5415aa75f1d0`。

## 1. P0

### P0-1 双端截图没有在同一个 390 逻辑宽度下渲染

- 证据：Android 原图为 `1170×2532`、density 480，即真实 `390×844dp`；
  Harmony 原图为 `1320×2232`，只按像素重采样成 `390×659`。
  `tools/qh_page_goldens.sh:21` 与 Harmony `verify-task-flow.py:168` 的采集方式不同。
- 量化：两端 QhButton 源码都要求 48 高（Android `QhButtons.kt:99`，
  Harmony `QhPrimitives.ets:57`）。归一化后 Android 按钮为 48px，Harmony
  按钮约 40px，说明 Harmony 先在更大的逻辑宽度排版，再缩到 390；热图中的
  字号、间距、触控区差异包含统一的约 0.83 缩放误差。
- Android 期望：在 `390×844dp` 下完成布局，或至少保留可换算的 density 元数据。
- Harmony 现状：1320 宽截图直接重采样到 390，页面不是按 390 逻辑宽度重新布局。
- 修正建议：Harmony 模拟器改为 390 逻辑宽、844 逻辑高后重截；或在截图脚本中
  固定设备 density/width，不再只做像素重采样。报告必须同时写原图物理尺寸、
  density 和逻辑尺寸。
- 是否属于允许差异：否。该项不解，P1 中的字号和间距只能做结构判断，不能做像素结论。

### P0-2 Harmony 指定截图尚未接入共享 fixture

- 证据：Android 今天为 `3 项待完成`（1 条逾期、2 条今天），Harmony 为
  `2 项待完成`（1 条逾期、1 条今天）。Android 已由
  `QhParityFixture.kt` 读取共享 `fixtures.json v1`；指定 Harmony 证据仍由
  旧版 `seed-task-evidence.py:67` 生成，只创建 1 条今天任务。
- 任务编辑器同样错配：Android 是“产品发布 / 学习 / 中 / 20:00 / 检查项”，
  Harmony 截图是“收集箱 / 生活 / 高”，且无时间。对比图里的文案和 badge
  差异不能归因于组件。
- 快照也未覆盖当前源码：Harmony `task-editor-390.png` 时间戳为 04:49，
  `TaskEditorPage.ets` 为 05:37；当前源码已增加重复入口，但截图没有。
- Android 期望：两端共用同一份版本化 fixture JSON，并记录源提交、截图表和生成时间。
- Harmony 现状：指定截图使用旧手写 seed；当前工作树的 `seed-parity-fixture.py`
  尚未提交、也尚未生成新截图，不能算作 fixture 已对齐。
- 修正建议：Harmony 提交 fixture seed，按 `screens.today` 等集合重建数据库并重截；
  截图前固定提交/构建哈希，拒绝比 fixture 或源码旧的证据。
- 是否属于允许差异：否。该项会使所有业务页面的信息层级和计数比对失效。

### P0-3 快速录入缺少自然语言解析与可编辑 chip 回显

- 证据：Android `QuickAddDialog.kt:99` 调用 `QuickAddTextParser.parse(title)`，
  将日期、提醒、优先级、清单和标签解析为可撤销 chip；Harmony
  `TaskQuickAddSheet.ets:90` 直接保存独立的标题/描述字段，只提供清单、分类、
  日期/时间和优先级控件。
- Android 期望：遵循 `docs/parity/FEATURES.md:54`，标题输入识别今天/明天、
  具体时间、`#标签`、`@清单`、优先级和提前提醒，并在提交前显示可编辑回显。
- Harmony 现状：没有解析器，没有解析结果 chip，也没有“详细设置”入口；
  截图仍是空白结构化表单。
- 修正建议：把 `QuickAddTextParser` 的输入输出向量移植到 ArkTS，标题输入后生成
  `date / time / reminder / project / tag / priority` chips；chips 可单独清除并
  不破坏原文。保留描述为独立字段，但保存时标题取解析后的净标题。
- 是否属于允许差异：否。这是用户可见的输入模型和功能缺口。

### P0-4 任务编辑器容器和返回层级不一致

- 证据：Android `QhTaskEditor.kt:275` 使用带遮罩、顶部 28dp 圆角和拖拽条的
  `Dialog + Surface` 底部面板；Harmony `TaskEditorPage.ets:496` 是占满页面的
  `Stack/Column`，没有遮罩和拖拽条。
- 契约：`docs/INTERACTION_REDESIGN.md:119` 明确任务详情使用底部上滑面板和拖拽条；
  `ANATOMY.md` 的 `QhSheet` 也要求 28 圆角和拖拽条。
- Android 期望：背景任务页仍可见但被遮罩，面板从底部覆盖 95%，关闭/返回先处理
  未保存修改。
- Harmony 现状：打开后变成无遮罩全屏页，返回路径和视觉层级与 Android 不同。
- 修正建议：将 `TaskEditorPage` 作为底部 Sheet 的页面内容，保留页面状态和回调；
  增加遮罩、28 顶部圆角、38×4 拖拽条，并统一返回时的脏检查。
- 是否属于允许差异：否。

### P0-5 任务编辑器字段和危险操作覆盖不足

- 证据：Android `QhTaskEditorAdvanced.kt:157` 的高级区包含分类、父任务、结束日期/时间、
  多提醒、看板、链接和删除；主区还有检查项、标签工具和重复入口。
  Harmony `TaskEditorPage.ets:249` 当前只有完成、日期、时间、标题、描述、清单、
  分类、优先级、重复和删除，没有检查项、标签、提醒、链接、父任务、
  看板、结束日期/时间，也没有未保存修改确认。
- Android 期望：满足 `docs/parity/FEATURES.md:70` 的完整字段、主/高级分区、
  保存、删除、返回脏检查、重复实例范围和保存失败恢复。
- Harmony 现状：当前截图缺少大部分主/高级字段；当前源码只补了重复入口，
  其余能力仍缺失。
- 修正建议：按 Android 基线先补“主区字段 + 高级折叠 + 删除/未保存确认”，
  再补检查项、标签和提醒；字段状态与 `QhTaskEditorResult` 对齐，不改变数据语义。
- 是否属于允许差异：否。

## 2. P1

### P1-1 今天页的区段卡结构和垂直节奏不同

- 证据：Android 将 `QhSectionHeader` 与任务行拼成一张连续卡，顶部 18dp 圆角、
  行尾 18dp 收口，区段间距 12dp，列表左右 14dp
  （`MainActivity.kt:3531`、`TaskPageComponents.kt:51`）。Harmony 的
  `TaskListView.taskSection` 让 40vp header 单独成卡，任务体再单独成 16vp 圆角卡，
  header 与任务体间距 8vp、区段间距 20vp、列表左右 16vp
  （`TaskListView.ets:31`）。
- Android 期望：区段头与任务体属于同一信息容器；行尾连续圆角；页级 12dp 节奏。
- Harmony 现状：头部与任务体被拆成两个悬浮块，视觉上更像两层导航而不是一个区段。
- 修正建议：Harmony 的 `taskSection` 改为连续 Surface；header 只保留上圆角，
  任务体只保留下圆角，区段间距收紧到 Android 基线。
- 是否属于允许差异：否。该项影响信息分组，不只是装饰。

### P1-2 页头标题和副标题字号不一致

- 证据：Android 今天标题使用 `headlineSmall`，实际 token 为 21sp/27sp，
  副标题使用 `labelLarge` 13sp + `MutedStrong`（`MainActivity.kt:3058`、
  `MainActivity.kt:3099`）。Harmony `QhTopBar` 标题使用
  `titleLargeSize` 19vp、副标题 `labelMediumSize` 11vp + `muted`
  （`QhNavigation.ets:52`）。
- Android 期望：页面主标题 21、副标题 13，形成明确的两级信息层级。
- Harmony 现状：标题和副标题都低 2vp，副标题对比度也更弱，页面在 390 宽下显得更轻。
- 修正建议：Harmony `QhTopBar` 改用 headline 21/27、labelLarge 13/18，
  副标题颜色改为 `mutedStrong`；`metaLabel` 保持 13。
- 是否属于允许差异：否。

### P1-3 任务行分类 badge 的填充和边框状态不同

- 证据：Android `TaskCategoryBadge` 使用分类色 11% 填充、8dp 圆角和
  emoji + 名称（`TaskPageComponents.kt:81`）。Harmony 实际任务行
  `QhTaskRow.ets:158` 只有 1px 分类色边框，没有浅色填充；Gallery 的
  `QhGalleryTaskRow` 却是浅色填充，Harmony 自身也不一致。
- Android 期望：分类 badge 使用浅色 tint 背景，无描边，信息块完整可扫读。
- Harmony 现状：实页为透明 + 边框，Gallery 为填充背景，两者状态不一致。
- 修正建议：Harmony 实页改为 `categoryBackground` 填充，移除 border；与
  `QhGalleryTaskRow` 共用同一分类 badge 结构。
- 是否属于允许差异：否。

### P1-4 编辑器主操作、日期状态和完成状态的控件语言不同

- 证据：Android 顶部用清单图标 + 红旗 + 保存勾选，日期/时间使用 48dp
  pill，完成用圆形 checkbox（`QhTaskEditorTopBar.kt:37`、
  `QhTaskEditor.kt:375`）。
  Harmony 顶部把清单/优先级/保存做成文字按钮，日期时间是无底色文字按钮，
  完成改为“完成 + Switch”（`TaskEditorPage.ets:195`、`TaskEditorPage.ets:253`）。
- Android 期望：主操作保持图标型工具位，日期/时间用 48 高 pill，完成是 checkbox；
  状态色只出现在图标和选中 pill。
- Harmony 现状：相同操作存在，但控件语言和焦点密度不同，顶部更像表单页而非编辑面板。
- 修正建议：统一为 Android 的工具位和 pill 结构；如果保留文字按钮，必须把字号、
  触控高度和与标题的间距写入共享 anatomy，不能两端各用一套。
- 是否属于允许差异：否。

### P1-5 Gallery 的页面壳、分区标题和组件密度不同

- 证据：Android Gallery 是独立 debug 页，顶部只有标题/主题切换，内容按
  `QhButton`、`QhTextButton` 等逐块展示，底部导航组件在列表内
  （`QhGalleryActivity.kt:114`）。Harmony 截图带产品式顶栏、常驻底栏、品牌 hero、
  编号分区和多标签 chip，内容更紧凑。
- Android 期望：Gallery 是组件目录；每个组件独立成块，状态标签可见，
  不把组件缩成产品页卡片。
- Harmony 现状：看起来是带 app shell 的展示页，顶部和底部的固定导航占用了对比空间，
  组件块更小且分区文案不同。
- 修正建议：明确 Gallery 是否允许带 app shell；若不允许，移除常驻底栏/hero，
  按 Android 的组件块顺序和密度重排。若允许，补进允许差异清单，避免热图误报。
- 是否属于允许差异：当前未定义，不能默认为允许。

### P1-6 图标覆盖和来源不满足统一 SVG 源

- 证据：Android 有 46 个 `design/icons/svg/*.svg`，页面统一通过 `QhIcon`。
  Harmony 的 `QhGlyph.ets` 只有 13 个可见绘制分支、14 个接受值，
  其中 12 个能对应 46 个共享语义，`left=back` 是别名，`right` 没有共享等价物；
  34 个共享语义未覆盖。缺少的常用项包括 reminder、repeat、pin、link、settings、
  filter、sort、checklist、tag、completed、edit、delete、flag、folder_open。
- Android 期望：同一套 SVG 语义名在两端都有对应图标，页面通过统一图标入口使用。
- Harmony 现状：手写 ArkUI 线框子集，没有读取 `design/icons/icons.json` 或 SVG。
  `task-editor-390.png` 在 04:49 生成，而 `QhGlyph.ets` 在 05:28 仍有修改，
  截图也不是当前图标覆盖。
- 修正建议：Harmony 生成/导入同一批 SVG 或按 `icons.json` 生成等价 `Image`/vector
  资源，先补齐高频 20 个；`QhGlyph` 只做临时兼容层，并在审计中单独统计。
- 是否属于允许差异：否。`design/parity/README.md` 的失败判定明确禁止改用
  SymbolGlyph 或另一套图标实现。

## 3. P2

### P2-1 空态图标语义和图形不同

- 证据：Android 空态已统一到 `QhEmptyState`（`QhFeedback.kt:163`），今天页传
  `Today` 日历图标；Harmony `QhEmptyState` 固定使用 `inbox` 图形
  （`QhBusiness.ets:227`）。两侧圆底均为 72，文字层级已经对齐。
- Android 期望：空态图标表达“今天无安排”时使用今天/日历语义。
- Harmony 现状：同一空态使用收件箱语义，和页面标题不一致。
- 修正建议：给 `QhEmptyState` 增加 `iconKind`/`icon` 参数，页面显式传 today/calendar；
  共享空态默认仍可用 inbox。
- 是否属于允许差异：否，属于语义图标错误。

### P2-2 QhGlyph 线宽、端点和光学尺寸不统一

- 证据：`QhGlyph.ets` 同一组件内混用 1.5、1.8、2 的线宽
  （例如 task/calendar 与 menu/close）；`right` 是带杆箭头，
  共享 `chevron_right.svg` 是折线箭头。Android SVG 全部为 24×24、2px、
  round cap/join。
- Android 期望：所有语义图标共享 24×24、2 线宽、圆端点，光学尺寸一致。
- Harmony 现状：不同 kind 的线宽和箭头造型不同，部分图标看起来偏粗或偏短。
- 修正建议：直接用共享 SVG 生成资源；过渡期至少统一到 2px、round cap/join，
  并把 `right` 改成共享 chevron 或新增明确的 `arrow_forward` 语义。
- 是否属于允许差异：否。

### P2-3 系统导航栏和状态栏外观不同

- 证据：Android 截图为三键导航且状态栏时间不同；Harmony 为系统手势条/底部白色区域，
  截图时间也不同。
- Android 期望：只保证背景连续、图标明暗正确和内容避让。
- Harmony 现状：系统导航和状态栏由平台决定，与 Android 不可逐像素对齐。
- 修正建议：保留原生系统组件，不纳入品牌视觉；比对时裁掉或标注系统栏。
- 是否属于允许差异：是。属于 `design/parity/README.md` 允许清单。

### P2-4 字体栅格化和缩放后的文字抗锯齿不同

- 证据：Harmony 图片由 1320 宽重采样到 390，中文笔画出现明显缩放发灰；
  Android 1170 原图为 3x 像素映射，字形边缘更锐利。
- Android 期望：字号、行高和字重一致后再比较栅格化。
- Harmony 现状：当前热图把重采样差异和字体差异混在一起。
- 修正建议：先解决 P0-1 的 390 逻辑视口，再按同一字号/行高比较；抗锯齿差异本身允许。
- 是否属于允许差异：是，但前提是先完成 P0-1。

## 4. Android 自检与修复

本轮并排发现并已修 Android：

1. 今天/日历空态曾绕过 `QhEmptyState`，使用 124/104/44 的私有装饰；已改为
   72 圆底 + 28 图标，并把今天空态文案对齐共享 `gallery-data.json`。
2. `QhButton` / `QhTextButton` 之前继承调用方的 `bodyLarge`，Gallery 按钮文字为 15sp；
   已强制 `labelLarge`，与 Harmony 13vp/18vp 对齐。
3. `QhButton` loading 曾在内容后追加进度和 spacer，导致按钮变宽；已改为内容占位 +
   覆盖进度，宽度保持不变，并补交互回归。
4. `QhTaskRow` 曾用 `◷/↻/☑` Unicode 充当产品图标；已改为 QhIcon 的
   `AccessTime/Repeat/Checklist` SVG 语义图标。
5. Android 页面 seed 已迁到共享 `fixtures.json v1`，`QhGoldenSeedActivity`
   不再手写任务；debug asset 与共享文件字节一致。
6. `QhTaskEditor.kt` 已从约 1176 行拆为 731 行主状态文件、顶部栏、高级面板和
   pickers 四个文件；外部 props、回调和保存结果不变。

Android 静态审计仍为 0：页面层 Material 视觉组件、原生日期/时间选择器、
页面层 Material Icon 导入、QhIcon 临时 Material 映射、页面层
`MaterialTheme.colorScheme` 取色；fixture 副本一致性通过。

## 5. 建议顺序

1. 先修 Harmony 截图：接入已冻结的 fixture v1、使用 390 逻辑视口后重截。
2. 再修 P0 业务差异：快速录入解析、编辑器 Sheet 容器和字段闭环。
3. 然后处理 P1：区段卡、页头字号、分类 badge、编辑器控件语言、Gallery shell。
4. 最后用共享 SVG 覆盖 46 个语义；图标未通过源文件审计前，不把视觉差异归为字体问题。
5. 修复后重新运行本文件顶部的七组对比；若只剩系统栏和字体栅格化，才可按允许差异验收。
