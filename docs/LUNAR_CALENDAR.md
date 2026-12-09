# 农历、节假日与农历重复

本文件是「月视图农历/节假日」与「农历重复任务」的共享体验契约。Android、HarmonyOS、CLI 和 Agent
工具读取同一份数据和同一条规则；实现差异按缺陷处理。

## 1. 共同体验

### 月视图农历与节假日

体验一句话：用户从「我的 → 月视图显示」打开农历与节假日开关，回到日历月视图，每一天在公历日期
下方看到农历日、节气或节日；法定放假日显示「休」，调休上班日显示「班」；关闭开关后恢复当前
只有公历日期的月视图。

两端必须相同：

- 入口与返回：「我的 → 月视图显示」，返回「我的」；设置即时生效，返回月视图不需要刷新。
- 默认：农历、节假日、纪念日全部关闭。首次安装和升级后的旧用户都保持关闭。
- 三个开关：
  - **农历与节气**：日期下方显示农历日；初一显示月份名（正月、二月……冬月、腊月），闰月加「闰」；
    二十四节气显示节气名。
  - **节假日**：显示法定节日和常见节日；节日名替换当天的农历/节气文字。法定放假日显示「休」，
    调休上班日显示「班」。关闭时不显示任何节日名和休/班标记。
  - **纪念日**：仅在「节假日」开启时可操作；开启后额外显示记者节、医师节、国家公祭日、澳门回归等
    纪念日。关闭时这些日期回落到农历/节气文字。
- 文字优先级：**节日 > 节气 > 农历日**。一个日期只显示一行次要文字。
- 休息标记：「休」只来自国务院公布的年度放假安排；「班」只来自同一份安排中的调休上班日。
  没有年度安排的年份，只在法定节日当天显示「休」，不猜测「班」。
- 视觉：次要文字使用 10sp，系统字号放大上限约 1.25 倍；公历日期仍是主信息。「休」使用独立的
  节假日红，「班」使用中性色，标记位于日期格右上角，不遮挡数字或任务条。长节日名保持单行省略，
  读屏保留完整名称。深色、浅色、200% 字号、选中态和今天态都要可读。
- 可访问性：日期格的读屏文本包含公历日期、次要文字、休/班和任务数量。
- 月历两种样式（简约、日程）都能显示次要文字；空间不足时优先保留日期、次要文字和任务点，
  不把文字压到系统栏或裁掉任务入口。
- 性能：一个月的 42 个日期只计算一次；翻月、切换样式和任务变化不得逐格重复转换农历。

### 农历重复任务

体验一句话：用户在任务排期面板选择「每年农历」，确认当前日期对应的农历月日，保存后任务在每年
同一农历月日再次出现；完成、跳过、编辑单次和结束条件与公历重复一致。

两端必须相同：

- 入口：任务编辑 / 快速录入 → 日期面板 → 重复 → 频率「每年农历」。与「每年」并列，不是隐藏在
  公历重复里的平台差异。
- 当前日期是锚点：选择「每年农历」时，把当前任务日期转换成农历月日并显示
  「每年农历十一月初五；修改任务日期可同步调整」。
- 标签：重复设置和日期面板显示「每年农历十一月初五」；间隔大于 1 时显示「每 2 年农历十一月初五」。
  任务行保留现有重复图标，不额外挤压标题。
- 结束条件：永不结束、指定日期、重复次数与公历重复一致；次数按农历实例计数。
- 单次完成、跳过、改期沿用现有实例覆盖和 excludeDates 机制，键仍是该次实例对应的公历日期。
- 闰月：锚点是闰月时记录 `lunarLeap=true`。该农历年有同一闰月时取闰月；没有闰月时回落到同月号的
  普通月，避免生日在无闰月的年份消失。锚点不是闰月时只匹配普通月。
- 旧客户端：`yearly_lunar` 是新的重复类型。旧版 Android/HarmonyOS/iOS 不展开未知类型，显示任务但
  不生成错误日期；不得用 `type=yearly` 加隐藏字段让旧客户端按公历展开。
- CLI / Agent：重复规则整体作为 JSON 透传；CLI 增加 `--repeat-lunar MM-DD`，Agent 的
  `task_create`/`task_update` 接受同一组 `lunarMonth`、`lunarDay`、`lunarLeap` 字段。

## 2. 数据格式

### 重复规则

```json
{
  "enabled": true,
  "type": "yearly_lunar",
  "interval": 1,
  "lunarMonth": 11,
  "lunarDay": 5,
  "lunarLeap": false,
  "endType": "never"
}
```

- `lunarMonth` 1–12，`lunarDay` 1–30，`interval` 1–99（按农历年）。
- 不写 `months` / `monthDays`，避免旧客户端误按公历展开。
- `dueDate` 仍是第一次实例的公历日期，必须与 `lunarMonth`/`lunarDay` 对应；由 UI/CLI 生成时校验。
- 服务端、同步、思源、备份都按不透明 JSON 原样保存，不需要数据库迁移。

### 共享数据

唯一源文件：`design/parity/lunar-calendar.json`。

- 1900–2100 农历年表、24 节气分钟偏移与逐年修正、节日定义、2024–2027 国务院放假安排、转换/节气/重复测试样本。
- `python3 tools/generate_lunar_calendar.py --write` 生成：
  - `app/src/main/java/com/qinghui/tasks/data/LunarCalendarData.kt`
  - `harmony/entry/src/main/ets/data/LunarCalendarData.ets`
  - `tools/qinghui-cli/internal/lunar/data_gen.go`
- `--check` 在 CI/门禁中校验生成文件与源数据一致；生成文件禁止手改。
- 节日分为 `statutory`（法定）、`common`（常见）、`observance`（纪念日）。同一日期多个节日时按
  法定 > 常见 > 纪念日取第一个。
- 年度放假安排只覆盖已公布年份；之后的年份回落到「法定节日当天为休」，不生成「班」。

## 3. 平台落地

### Android

- 设置：`AppSettings` / `CalendarDisplaySettings` 增加 `showLunar`、`showHolidays`、`showObservances`，
  默认 false；DataStore 键 `calendar_show_lunar`、`calendar_show_holidays`、
  `calendar_show_observances`。页面在「我的 → 月视图显示」中增加三个开关。
- 月历：`QhCalendarMonthPage` 用 `LunarCalendar.annotations(...)` 按月份缓存注解，
  `QhCalendarDayCell` 在日期下绘制次要文字和休/班标记。
- 重复：`TaskRecurrence.matchesRepeatDate` 增加 `yearly_lunar` 分支；
  `simpleRepeatConfig`、`repeatRuleLabel`、`RepeatSettingsSheet` 同步支持。

### HarmonyOS

- 设置：`AppPreferences` 增加三个布尔键，`SettingsPlaceholderPage` 的 `calendarCard()` 增加开关，
  `Index` 持有 `@Local` 并下传到 `CalendarWorkspace → CalendarMonthView → 两个网格`。
- 月历：新增 `LunarCalendar.ets`，`CalendarMatrixLogic.buildCalendarMonth` 生成每个
  `CalendarCellData` 的次要文字和休/班；两个网格渲染同一字段。
- 重复：`RepeatProjection.ets` 增加 `yearly_lunar`，`RepeatSettingsSheet.ets` 增加「每年农历」。

### CLI / Agent

- `qinghui task add/edit --repeat-lunar MM-DD`：生成上述 JSON；`--date` 与农历月日不一致时报错。
- `docs/agent-tools.schema.json` 的 `RepeatRule` 描述列出 `yearly_lunar` 字段；
  Agent 执行器已透传 repeat 对象，不需要新的存储字段。

## 4. 明确不做

- 本次不改 iOS 月视图；iOS 重复引擎遇到 `yearly_lunar` 不展开，符合旧客户端降级规则。
- 不做农历生日提醒的独立类型、不做农历每月/每周重复、不做用户自定义节日。
- 不做服务器端 occurrence 展开；仍由客户端按查询区间投影。
- 不根据推测生成未公布年份的调休「班」日期。

## 5. 验收

- 纯逻辑：农历转换、闰月、节气、节日优先级、休/班、农历重复的下一次日期。
- 构建：Android 单测与 Debug 构建；Harmony 单测与 HAP 构建。
- 数据：`python3 tools/generate_lunar_calendar.py --check`。
- 设备：仅在需求方当轮明确要求时执行；未执行时写明「未做设备验收」。
