# 双端行为测试向量

更新时间：2026-11-17

共享向量文件：`design/parity/behavior-vectors.json`

目标：把不属于像素截图的领域行为固定为同一组输入/输出，Android 与 HarmonyOS
分别调用自己的生产实现，按稳定 `id` 逐项对照。

## 1. 文件格式

顶层字段：

- `version`：向量版本，当前为 `1`。
- `baseDate`：默认基准日，`YYYY-MM-DD`；单个向量可以覆盖。
- `quickAdd`、`repeat`、`matrix`、`views`、`dateLabels`：五类向量数组。

每个向量必须有唯一且稳定的 `id`，建议使用
`类别-场景-边界`，例如 `repeat-exclude-and-complete-instance`。

当前数量：quickAdd 5、repeat 6、matrix 6、views 2、dateLabels 6，共 25 条。

## 2. 语义

### quickAdd

输入：`input`、`baseDate`。
输出：`title`、`dueDate`、`reminderTime`、`priority`、`tagNames`、`projectName`。

- `reminderTime` 是解析后的有效提醒时间；带“提前 N 分钟”时已经扣除提前量。
  Android 当前不单独暴露 dueTime，`reminderTime` 即该链路的提醒时间。
- `priority` 使用 wire 值：`none`、`low`、`medium`、`high`。
- `tagNames` 保持输入顺序并去重；`projectName` 可为 `null`。

### repeat

输入：`task.id/title/dueDate/dueTime/repeat` 和查询窗口 `window.start/end`。
输出：

- `occurrenceDates`：投影实例的 `scheduleDate`，按生产顺序。
- `instanceDates`：实例对应的原始系列日期 `repeatInstanceDate`。
- `titles`：仅在被改期覆盖标题时提供。
- `completedDates`：已完成实例的 `repeatInstanceDate`。

覆盖：每周/每两周、每月 31 日、2 月 29 日、结束次数、excludeDates、
instances 完成与改期。改期向量使用“原日期在窗口外、改期后进入窗口”的场景，
要求两端都保留原始实例日期。

### matrix

输入：`referenceDate`、`priority`、`dueOffsetDays`、`completed`。
输出：`expectedQuadrant`，取值为：

- `ImportantUrgent`
- `ImportantNotUrgent`
- `NotImportantUrgent`
- `NotImportantNotUrgent`

`dueOffsetDays = null` 表示无日期。紧急窗口为“到期日 ≤ 基准日 + 3 天”。

### views

输入：共享 fixture 路径、`screen`、`baseDate`。
输出：

- `today` 场景：`overdue`、`active`、`completed` 计数。
- `matrix` 场景：四个象限计数。

Android 使用真实 `todayTaskOccurrences`、`overdueTaskOccurrences` 和
`matrixQuadrant` 计算，不在测试中复制期望值逻辑。

### dateLabels

输入：`function`、`date`、可选 `baseDate`。
输出：`expected` 文案。

- `calendarAgendaDateLabel`：今天/明天/其他日期和跨年。
- `todayDisplay`：任务页日期标题。

## 3. Android 校验

测试：`app/src/test/java/com/qinghui/tasks/BehaviorVectorsTest.kt`

直接调用生产代码：

- `QuickAddTextParser.parse`
- `Task.repeatOccurrences`
- `matrixQuadrant`
- `todayTaskOccurrences` / `overdueTaskOccurrences`
- `calendarAgendaDateLabel` / `todayDisplay`

运行：

```bash
./gradlew :app:testDebugUnitTest --tests 'com.qinghui.tasks.BehaviorVectorsTest'
```

当前通过：76 个 JVM 单测总数，`BehaviorVectorsTest` 7 个测试方法覆盖 25 个向量
（其中一个方法导出 Android 实际结果供 comparator 使用）。

已做负向验证：临时把 `quick-add-relative-chinese-time.title` 改成
`交周报-故意错误` 后测试失败，恢复后通过；说明测试读取向量而不是复制期望值。

## 4. HarmonyOS exporter / comparator

HarmonyOS 需要实现两个薄层：

1. **exporter**：读取同一个 `behavior-vectors.json`，对每条向量调用 ArkTS
   生产实现，输出相同字段：
   - quickAdd：净标题、日期、有效提醒、优先级 wire 值、标签名、清单名；
   - repeat：occurrenceDates、instanceDates、titles（可选）、completedDates；
   - matrix：象限枚举名；
   - views：fixture 计数；
   - dateLabels：格式化文案。
2. **comparator**：按 `id` 配对，逐字段比较；数组保持顺序，`null` 与空数组
   必须区分。失败时输出 `id + 字段 + expected + actual`。

建议 Harmony 增加一个 `behavior-vectors` 脚本或测试类，把结果写成
`docs/harmony/evidence/behavior-vectors.json`，再由同一 comparator 汇总。

## 5. 通用比较器

脚本：`tools/behavior_vectors_compare.py`

```bash
python3 tools/behavior_vectors_compare.py \
  --actual docs/harmony/evidence/behavior-vectors.json
```

可选 `--expected` 指定期望文件，`--json-out` 输出机器可读报告。

实际 JSON 格式：

```json
{
  "version": 1,
  "source": "harmony",
  "results": {
    "quickAdd": [
      {"id": "quick-add-relative-chinese-time", "actual": {"title": "交周报", "dueDate": "2026-11-18"}}
    ],
    "repeat": [],
    "matrix": [],
    "views": [],
    "dateLabels": []
  }
}
```

- `results.<category>[]` 必须包含稳定 `id`。
- 实际字段放 `actual` 对象；也兼容示例格式里的 `expected` 对象或直接平铺字段。
- comparator 只比较共享向量声明的字段；额外实际字段不判失败。
- 数组按顺序比较，`null` 与空数组不相等。
- 缺少 id、多余 id、重复 id 均退出 1。

Android 生成正样例：

```bash
./gradlew :app:testDebugUnitTest \
  --tests 'com.qinghui.tasks.BehaviorVectorsTest.exportAndroidActualResultsForComparator'
python3 tools/behavior_vectors_compare.py \
  --actual app/build/test-results/behavior-vectors-android.json
```

仓库保存的正样例：`tools/testdata/behavior-vectors/android-actual.json`。
负样例：

- `negative-field.json`：标题字段错误。
- `negative-missing-id.json`：缺少一个 repeat id。
- `negative-extra-id.json`：多出一个 matrix id。

三个负样例都应报告具体 id/字段并退出 1。

## 6. 失败定位

1. 先看失败信息中的 `id` 和字段名。
2. quickAdd 失败：检查日期/时间正则、提前提醒扣减、元数据移除后的净标题。
3. repeat 失败：检查 interval、weekDays/monthDays、endCount、excludeDates、
   instances 的 `date`/`completed` 覆盖语义。
4. matrix 失败：检查重要性和“3 天内到期”边界。
5. views 失败：先确认 fixture 版本与 `design/parity/fixtures.json` 一致。
6. dateLabels 失败：检查基准日注入和 Locale/星期格式。
