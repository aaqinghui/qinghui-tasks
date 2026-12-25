# 助手第三轮体验反馈与修正方案

> **已归档的历史阶段文档。** 本文记录第三轮当时的需求、调研与实现结果；其中“运行包源码归属”
> 等待决定项已在同轮实现并迁入 `tools/agent-runtime/`。当前契约以
> [docs/ASSISTANT_ARCHITECTURE.md](../../ASSISTANT_ARCHITECTURE.md) 为准。

## 主人原始需求

安装第二轮 Android 包后，主人反馈：

1. 问“这周完成了哪些任务”却先调用“查询任务与日程”，查询完成后在工具行下面直接显示“已完成任务”卡片；主人要的是 AI 回复里的“这周的任务卡片”，不是工具调用卡。
2. 查询失败过一次，错误是日期必须是 `YYYY-MM-DD`，说明模型不知道或没有正确遵守日期参数格式。
3. AI 的查询流程和范围不透明，进行了“全部的任务与日程”查询，不符合“本周”意图。
4. 卡片标题写“15 项”，点击“显示全部 15 项”后仍然只显示 6 项，实际没有展开。
5. 主人希望卡片由 AI 回复中的占位符决定位置：工具结果生成受控卡片数据，模型在回复文本中放入占位符，Flutter 渲染时解析并替换成卡片。
6. 左上角模型胶囊本身观感可以，但点击后周围仍有超出区域的阴影/水波纹；同类按钮不应无条件加阴影。

## 已确认的代码事实

### 卡片位置错误

- `lib/features/assistant/assistant_process.dart` 的 `_ToolCallRow` 在工具行后直接渲染
  `_AgentCardSurface`。
- 因此每次 `task_list` 成功都会自动生成一张卡；工具失败和重试也会形成多张卡，卡片与
  AI 最终回复没有绑定关系。
- 这正是主人看到“查询任务与日程”下方出现卡片、下一次查询又出现一张空卡的原因。

### 日期格式和查询语义不充分

- `assets/agent/index.html` 中 `task_list` 的运行时 schema 把 `from`、`to` 定义成未带
  说明的字符串；没有告诉模型必须使用 `YYYY-MM-DD`。
- `lib/application/agent_tool_arguments.dart` 严格要求 `^\d{4}-\d{2}-\d{2}$`。
- `lib/application/agent_tool_reads.dart` 的 `from`/`to` 实际比较的是
  `task.dueDate ?? task.endDate`（任务计划/到期日期），不是 `task.completedAt`。
- 因此当前 `task_list(status=completed, from=本周一, to=本周日)` 也不能准确回答
  “本周完成的任务”；它返回的是“计划日期落在本周且已完成的任务”。
- `task.completedAt` 在任务模型和数据库中已经存在，并且“本周回顾”功能已经在使用它；
  缺的是 Agent 查询参数和返回字段。
- `_taskJson` 也没有返回 `completedAt`，模型和卡片无法判断任务实际完成时间。

### “显示全部”可能的状态问题

- `assistant_cards.dart` 的 `_TaskCollectionCard` 以 `_expanded` 控制全部展开，
  `onPressed` 调用 `setState(() => _expanded = !_expanded)`。
- 代码路径在静态阅读上应切换到全部任务，但主人安装包中的按钮点击后没有变化。
  不能把源码“看起来正确”当成已解决，必须用 15 项任务、streaming→final 快照切换、
  工具调用追加和页面滚动组合复现。
- 需要重点验证：卡片是否在流式消息转为最终消息时被重建并丢失 `_expanded`；
  卡片/工具行是否缺少稳定的 callId key；点击后是否因父级重建立即回到折叠态。

### 模型胶囊“阴影”

- `assistant_model_menu.dart` 的胶囊本身只有 `surface` 底色、`line` 描边和圆角，没有
  `boxShadow`。
- 真正超出区域的是 `QhMenuButton` 使用 `PopupMenuButton` 的 `InkWell`，
  全局主题使用 `InkSparkle.splashFactory`；点击后水波纹落在最近的 Material 上，
  没有限制在胶囊边界内，看起来就像超出区域的阴影。
- 因此修复方向不是继续加/改阴影，而是给模型胶囊使用无 splash 或裁剪到圆角的触发层。

## 第三轮目标

### 1. 意图与查询契约先修正

“本周完成了哪些任务”必须成为可测试的查询意图，而不是依赖模型猜 `from`/`to`：

- 为任务读取增加明确的完成时间筛选，例如 `completedFrom`、`completedTo`，或者在
  `task_list` 上增加明确的 `dateField=completed`；不能复用未说明语义的 `from/to`
  悄悄改变现有到期日期查询。
- `from/to` 和完成时间参数必须带类型、格式与示例说明。模型需要知道今天是哪一天、
  周一和周日如何计算；`current_time` 结果应继续提供当前本地日期。
- `_taskJson` 返回 `completedAt`（本地显示由调用方转换），列表卡标题同时依据实际筛选
  条件生成，例如“本周已完成任务”而不是泛化成“已完成任务”。
- 如果模型提出“本周已完成”，但缺少可用完成时间范围，工具应返回可恢复的参数错误，
  而不是自动退化成“全部已完成”。
- 工具调用参数摘要要写明范围，例如“状态：已完成 · 完成时间：2026-12-21 至
  2026-12-27”，让用户能判断查询是否符合意图。
- 内部辅助工具（如 `current_time`）不应默认出现在用户主流程中，除非展开“过程”；
  减少“为什么先查时间/查询任务”的打断感。

### 2. 卡片放回 AI 回复中，不再绑定工具行

主人提出的“占位符 + 渲染时替换”方案可行，且比当前工具行自动附加卡片更符合对话体验。
推荐协议如下：

1. 工具执行完成后由 Flutter 宿主生成受控卡片，并返回一个仅供本轮的引用，例如
   `cardRef: "qhc:..."`；模型不接触卡片数据结构或样式。
2. 模型在回复文本中使用独立段落占位符：

   ```text
   这周共完成了 3 项任务：

   [[qh-card:qhc-...]]

   需要我按清单分组吗？
   ```

3. Flutter 在渲染回复时解析占位符，只用当前轮、当前会话、当前数据空间生成过的
   `cardRef` 解析卡片；未知、伪造、过期或重复引用直接移除或降级为文字，不执行任何 HTML。
4. 卡片不再在 `_ToolCallRow` 下自动显示。工具行只保留折叠的调用/状态/错误信息。
5. 如果模型遗漏占位符，宿主把已生成的卡片放在最终回复末尾作为降级，不让数据丢失；
   但不会放回工具调用行下面。
6. 卡片本身仍由 Flutter 注册表渲染，保留真实任务 ID、只读外部日程、审批边界和
   Live task 状态读取。占位符只决定位置，不决定数据或安全规则。

这能同时解决：卡片时机不对、每查一次就多一张卡、最终文字与卡片分开、工具失败也出卡。

### 3. “显示全部”问题收口

- 为每张卡使用稳定的 `callId` key，折叠状态至少以会话/消息/卡片引用为身份，避免
  streaming→final 或列表重建时状态被清空。
- 卡片头部显示“共 N 项”，展开前明确“当前显示 M 项”，点击后必须真实渲染 N 项。
- 增加回归测试：15 项任务、6 项折叠、点击后计数和所有任务标题出现、再次点击恢复、
  streaming 到最终快照后仍保持展开；同时覆盖外部日程夹在任务中的数量。
- 如果工具返回 `truncated=true`，必须说“本次仅返回前 N 项”，不能把“显示全部”误解成
  未返回的全量数据。

### 4. 模型胶囊点击反馈收口

- 去掉胶囊点击时覆盖到外部的 `InkSparkle` 水波纹，改为无 splashes 的触发层，或使用
  裁剪到胶囊圆角的 `MenuAnchor`/自定义按钮。
- 胶囊不添加 `boxShadow`/elevation；按压只允许在自身轮廓内做轻微状态变化。
- 同时检查三个点、新建会话等顶栏图标，确保它们不用未被裁剪的全局水波纹冒充阴影。

## 需要补调研或实验的点

以下为实施前识别的风险；除真实模型参数抽样外，本轮已在代码中处理。

1. **Agent 运行包源码归属**：当前 `assets/agent/index.html` 是压缩产物，工具 schema
   和系统提示在包内；只在 Flutter host 端做 best-effort 后缀无法给模型可靠的参数说明。
   第三轮应先决定把运行包源码/构建流程纳入 Flutter 仓库，还是继续保持 bundle + host
   兼容层；不能把编辑压缩文件作为长期方案。
2. **占位符在 Markdown AST 中的位置**：当前模型回复由 `agentMarkdown` 事件下发 AST，
   占位符可能落在 paragraph/inline 文本节点。需要先用真实模型样例确认格式，再设计
   AST 切分器；解析失败必须回退普通文本。
3. **完成时间筛选的兼容性**：新增完成时间参数不能改变既有 `task_list(from,to)` 的
   到期/结束日期语义；需核对现有工具调用测试和旧会话历史。
4. **查询失败原因日志**：需要采集真实失败调用的 arguments 与错误，确认是模型格式错误、
   时区边界还是参数名不一致；不能只从截图猜。

## 验收清单

- 输入“这周完成了哪些任务”时，工具调用范围明确为本周边界，卡片标题为“本周已完成任务”，
  且不出现“全部已完成”的 15 项结果混入。
- 成功查询后，AI 最终回复中的占位符位置出现卡片；工具行下不再自动出现卡片。
- 工具失败一次后，不生成卡片；成功结果只生成一张卡且可由本轮引用解析。
- “显示全部 15 项”后实际渲染全部 15 项，streaming→final 后展开状态不丢失。
- 模型胶囊点击不出现超出胶囊边界的阴影/水波纹，胶囊本身没有新增阴影。
- 占位符伪造/未知/重复/跨会话引用不泄露卡片，不渲染任意 HTML。
- 浅色、深色、200% 字号、减少动态效果、读屏和键盘焦点均有测试。

## 第三轮实现结果

- 运行包源码已迁入 Flutter 仓 `tools/agent-runtime/`，`scripts/fetch-agent-runtime.sh`
  改为本地 `npm ci`（缺少依赖时）+ `npm run build` 并写入 `assets/agent/index.html`，
  不再从旧原生仓库拉取压缩产物。
- `task_list` schema 补齐 `from/to` 的日期格式与到期日语义、`completedPreset=this_week`、
  `completedFrom/completedTo`、`status` 枚举、`query` 和 `limit` 范围；`task_update.patch`
  与 `task_create.repeat` 也补充了字段说明。工具契约测试改为核对 Flutter 的
  `AgentToolCatalog` 和 schema 关键约束。
- `task_list` 新增真实完成时间筛选：`completedPreset=this_week` 按设备本地时区周一至周日，
  支持 `completedFrom/completedTo`，要求 `status=completed`，排除外部日程，并返回
  `completedAt` 与 `completedOccurrenceDates`；旧 `from/to` 仍只筛到期/结束日期。
- 同一用户轮内相同参数的只读工具调用复用宿主缓存，避免模型重复查询同一批任务；
  新发送、新会话、切换工作区和运行时重建会清空缓存。
- 卡片不再挂在 `_ToolCallRow` 下。宿主工具回调返回 `cardRef`，模型在回复中用
  `[[qh-card:<cardRef>]]` 占位；Flutter 同时解析 Markdown AST 和纯文本 fallback，
  只接受当前轮 toolCalls 中的卡片引用，未知/伪造/重复引用忽略，模型漏写时卡片放到回复末尾。
  复制文本会移除占位符。
- 修复“显示全部”的 clamp：展开后不再被 `collapsedCount` 截回 6 项；卡片状态使用
  PageStorage 和稳定 key，卡片上限与默认查询上限对齐为 100 项，超出时明确显示截断。
- 模型胶囊去掉 `Expanded` 命中区，使用局部 `NoSplash` 主题和零 padding 触发层，
  不再产生超出胶囊的 InkSparkle 水波纹；胶囊本身没有 boxShadow。
- 新增/扩展测试覆盖：完成时间与到期日分离、重复任务 occurrence、外部日程排除、
  schema 约束、cardRef 持久化、占位符 AST/纯文本解析、15 项展开、流式/最终状态、
  胶囊命中区与无 splash。`tools/agent-runtime` 的 `npm test` 通过。
- 本批未重新构建 Android APK/HAP/iOS 产物，未启动真机或模拟器；设备验收仍需重新打包后进行。
