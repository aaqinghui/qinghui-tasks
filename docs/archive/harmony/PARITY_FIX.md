# 清辉清单 HarmonyOS M4a Parity Fix

## 1. 范围

本波只处理并排审计 P0 业务差异：

- P0-3 快速录入自然语言解析与可编辑 chip；
- P0-4 任务编辑器底部 Sheet；
- P0-5 编辑器字段闭环和未保存确认。

同时完成指定视觉同步：今天连续区段卡、页头字号、分类 badge tint、编辑器顶部
图标工具位、48 高日期/时间 pill 和完成 checkbox。

不包含：提醒系统调度、账号/HTTP 同步、Gallery shell、共享 SVG 图标。

## 2. 快速录入解析

实现文件：`data/QuickAddParser.ets`。

输出：

| 字段 | 说明 |
| --- | --- |
| `title` | 删除日期、时间、属性 token 后的净标题 |
| `dueDate` | `YYYY-MM-DD` 或空 |
| `time` | 到期时间 `HH:mm` |
| `reminderTime` | 提前提醒后的提醒时刻 |
| `advanceMinutes` | 提前分钟数 |
| `priority` | none/low/medium/high |
| `tagNames` | 标签名数组 |
| `projectName` | 清单名 |

与 Android 保持一致的核心字段是 `title/dueDate/reminderTime/priority/tagNames/
projectName`。Harmony 额外返回未偏移的 `time` 和 `advanceMinutes`，用于同时保存
到期时间与提醒。

### 固定向量

基准日：`2026-11-13`。

| 输入 | 净标题 | 日期 | 时间 / 提醒 | 属性 |
| --- | --- | --- | --- | --- |
| 明天下午三点交周报 | 交周报 | 2026-11-14 | 15:00 / 15:00 | - |
| 今晚8点健身 | 健身 | 2026-11-13 | 20:00 / 20:00 | - |
| 下周一10:00例会 | 例会 | 2026-11-16 | 10:00 / 10:00 | - |
| 明天交周报 #工作 #周报 @公司 !高 | 交周报 | 2026-11-14 | - | 高 / 工作,周报 / 公司 |
| 明天下午3点开会 提前30分钟 | 开会 | 2026-11-14 | 15:00 / 14:30 | - |
| 2027年1月2日年度复盘 | 年度复盘 | 2027-01-02 | - | - |
| 月底归档 | 归档 | 2026-11-30 | - | - |
| 下个月15号续费 | 续费 | 2026-12-15 | - | - |
| 整理版本2的发布说明 | 原文 | - | - | 普通数字不误判 |
| 周末整理房间 | 整理房间 | 2026-11-15 | - | - |
| 5天后提交材料 | 提交材料 | 2026-11-18 | - | - |
| 明天18:00整理本周项目计划 #本周 !高 | 整理本周项目计划 | 2026-11-14 | 18:00 / 18:00 | 高 / 本周 |
| 后天上午9点半评审 !p1 | 评审 | 2026-11-15 | 09:30 / 09:30 | 高 |
| 今天晚上8点15分跑步 @生活 #健康 | 跑步 | 2026-11-13 | 20:15 / 20:15 | 生活 / 健康 |
| 明天14:30客户沟通 提前2小时 | 客户沟通 | 2026-11-14 | 14:30 / 12:30 | 提前 120 分钟 |

另有非法时刻、日期 label 等边界测试。Hypium 共 15 条 parser 用例。

### Chip 行为

- 标题变化时实时重新解析；
- chip 显示有效日期、时间、提前提醒、优先级、清单和标签；
- chip 点击可打开日期/时间/清单/分类/优先级选择器；
- chip 右侧 48 触控关闭按钮单独清除解析值；
- 清除不改原始输入；
- 清除日期后保存 `scheduleDate` 为空；
- 解析后仍可手动覆盖；
- 保存使用净标题和当前有效 chip 值。

## 3. 编辑器 Sheet 与字段

### 容器

- 背景任务页保留并覆盖遮罩；
- Sheet 高 95%、顶部 28 圆角；
- 38×4 拖拽条；
- 顶部固定图标工具位；
- 底部固定保存栏；
- 键盘弹出后 Sheet 和底部栏贴 IME；
- 主内容独立滚动。

### 字段矩阵

| 区域 | 字段 | 存储 |
| --- | --- | --- |
| 主区 | 日期、时间 | `schedule_date` / `schedule_time` |
| 主区 | 完成 | `completed` |
| 主区 | 标题、描述 | `title` / `note` |
| 主区 | 检查项 | `checklist_json` |
| 主区 | 多提醒 | `reminders_json` |
| 主区 | 标签 | `tag_ids_json` |
| 工具位 | 清单、分类、优先级 | `project_id` / `category_id` / `priority` |
| 高级 | 结束日期/时间 | `end_date` / `end_time` |
| 高级 | 父任务 | `parent_id` |
| 高级 | 看板 | `kanban_status` |
| 高级 | 链接 | `url` |
| 高级 | 重复 | `repeat_json` |

`end_time` 和 `url` 是 schema v2 兼容新增列，默认空字符串；v1 数据无损升级。
检查项和提醒使用 `TaskJson.ets` 编解码，非法 JSON 返回空列表。

### 重复实例范围

重复 occurrence 默认“仅本次”：

- 保存只写 `repeatJson.instances[originalDate]`；
- 完成、改期、结束时间、链接、提醒、检查项和标签都可覆盖；
- 删除写 `excludeDates`；
- 切换到“整个系列”后编辑系列模板；
- 系列删除使用整条任务软删除。

### 未保存确认

- dirty 由标题、描述、字段、检查项、提醒、标签和重复 JSON 的签名计算；
- 顶部关闭、背景点击和系统返回都先确认；
- “继续编辑”保留当前状态；
- “放弃修改”关闭编辑器且不写数据库。

## 4. 视觉同步

- `QhTopBar` 标题改为 21/27，副标题 13/18 + `mutedStrong`；
- `TaskListView` 每区段只使用一张连续 Surface，区段间距 12vp，页面左右 14；
- `QhTaskRow` 分类 badge 使用分类 tint 填充，移除描边；
- 编辑器顶部使用图标工具位；
- 日期/时间使用 48 高自适应字号 pill；
- 完成状态由 Switch 改为圆形 checkbox；
- 200% 字体下日期/时间 pill、顶部保存和底部保存按钮仍可见。

## 5. 自动化

```bash
cd harmony
node scripts/check-gallery.mjs
hvigorw --mode module -p product=default -p module=entry@default assembleHap --no-daemon
hvigorw test --mode module -p product=default -p module=entry@default --no-daemon
```

结果：

- Gallery 文案/token 检查通过；
- ArkTS type check 和 HAP 构建通过；
- Hypium 43 用例通过；
- 其中 parser 15、checklist/reminder JSON 3、编辑器签名/日期 3、既有任务/重复/
  日历矩阵 22。

签名、安装、启动：

```bash
export QH_HDC_TARGET=127.0.0.1:15556
cd harmony
./scripts/build-sign-install.sh
```

结果：`verify-app`、安装和 `EntryAbility` 启动均成功。

## 6. 设备走查

设备：`127.0.0.1:15556`，`1170×2532 / 480dpi / 390×844vp`。

1. 输入“明天18:00整理本周项目计划 #本周 !高”，chips 显示明天、18:00、
   高优先级、`#本周`，净标题正确。
2. 清除日期 chip 后保存，SQLite `schedule_date` 为空；时间、提醒、标签和
   优先级仍写入。
3. 编辑器有遮罩、28 圆角、拖拽条，背景任务页可见。
4. 修改标题、描述、检查项、标签和提醒，保存后重开仍在。
5. 设置结束日期 `2026-11-18`、结束时间 `17:00`、父任务、看板 `进行中` 和链接，
   保存后 SQLite 字段完整。
6. 修改未保存时系统返回弹出“放弃未保存的修改？”；放弃后数据库保持旧值。
7. 键盘弹出时底部保存栏贴在 IME 上方。
8. 系统字体调到最大（约 200%）后，日期/时间 pill 和保存入口仍可见。
9. v1 数据库升级到 v2，`PRAGMA user_version=2`，新增两列存在。

## 7. 截图

目录：`docs/harmony/evidence/parity-fix/`。

| 文件 | 覆盖 |
| --- | --- |
| `quick-add-parsed.png` | 解析 chips、净标题、可清除状态 |
| `editor-sheet-top.png` | 遮罩、Sheet 顶部、pill、checkbox |
| `editor-advanced.png` | 高级字段和重复 |
| `today-sections.png` | 连续区段卡、页头字号、tint badge |

每个文件都有 `-390.png`，原图 `1170×2532`，归一化图 `390×844`。

## 8. 残余风险与下一波

- 未知 `#标签` 不自动创建标签元数据；
- 提醒只落库，系统通知调度不在本波；
- 编辑器仍未覆盖 Android 全部检查项交互细节和链接校验；
- P1 Gallery shell、共享 SVG 图标和 Glyph 线宽留待下一波；
- 周/三日/日/年/列表日历视图仍待补齐；
- 账号、HTTP 同步、冲突处理、Form Kit 尚未接入。

M4b 已在后续里程碑完成共享 SVG、Gallery 独立性、空态语义和 200% 字体适配，
见 `M4B_PARITY.md`。
