# 清辉清单 HarmonyOS 代理提醒

更新时间：2026-11-17

## 1. API 选择

当前基线是 HarmonyOS API 26。提醒主链路使用：

- `@kit.BackgroundTasksKit` 的 `reminderAgentManager`；
- `ReminderRequestCalendar` 和 `TimeZoneType.SYSTEM_TIME_ZONE`；
- `ActionButtonType.ACTION_BUTTON_TYPE_CLOSE`；
- `ActionButtonType.ACTION_BUTTON_TYPE_SNOOZE`；
- `subscribeReminderState` 动作状态回调；
- `@kit.NotificationKit` 的通知授权查询/请求；
- `WantAgent.parameters` 打开对应任务。

不使用 Android `AlarmManager`、`PendingIntent` 或 WorkManager 语义。API 26 的
代理提醒在应用冻结或退出后由系统接管，计划时间使用本地年月日时分。

## 2. 系统能力边界

API 26 的普通应用按钮只有两种稳定动作类型：

| 系统类型 | 应用文案 | 应用处理 |
| --- | --- | --- |
| `ACTION_BUTTON_TYPE_CLOSE` | 完成 | 通过状态回调把普通任务或重复实例标为完成 |
| `ACTION_BUTTON_TYPE_SNOOZE` | 稍后 10 分钟 | 取消当前 reminderId，登记 10 分钟后的新提醒 |

系统没有独立的“自定义完成动作”类型。把关闭按钮映射为完成是当前 API 下可解释的
实现，但通知本身已关闭；应用如果进程不在，状态会由系统缓存，并在下次注册回调时
补发。不能把这一限制描述成与 Android `BroadcastReceiver` 完全等价。

按钮动作回调只在应用进程存在时即时到达；进程退出后不能保证立刻执行。任务数据在
下一次应用启动注册 `subscribeReminderState` 时补写。

## 3. 提醒计划

纯逻辑位于 `entry/src/main/ets/data/ReminderPlan.ets`：

- `scheduleTime` 与 `remindersJson` 合并；
- 相同时刻去重；
- 非重复任务只保留晚于注入时钟的提醒；
- 重复任务通过 `repeatOccurrences` 动态投影共享策略的 366 天窗口；
- 最多 32 条/任务、128 条/全局；
- `completed`、`excludeDates`、实例删除和实例完成状态不生成计划；
- 实例改期后的 `scheduleDate`、时间和标题使用 override；
- 未来稍后提醒在完整对账时保留，但任务完成、删除或提醒时间编辑后清理；
- `localTimestamp`、`timestampAtOffset` 和 `reconcileSignature` 是固定时钟测试入口。

计划不会写入数据库任务表，也不为重复系列创建数百个任务行。

## 4. 持久映射

`ReminderRegistry` 使用 Preferences 保存：

- 系统返回的 `reminderId`；
- 稳定 `notificationId`；
- 任务 ID、原始重复实例日期；
- 计划日期、提醒时刻、触发时间；
- 标题、槽位和是否稍后提醒；
- 是否已经请求过通知授权；
- 最近一次对账签名。

映射用于：

1. 修改、完成、跳过或删除任务后取消旧系统提醒；
2. 收到系统状态回调时找到正确任务与重复实例；
3. 应用重启后恢复“稍后 10 分钟”计划。

## 5. 对账边界

`ReminderService.reconcile` 是唯一平台对账入口：

- `EntryAbility.onCreate` 初始化后执行一次；
- `onForeground` 执行；
- `TIME_CHANGED` / `TIMEZONE_CHANGED` 系统公共事件触发；
- 每次任务 insert/update 后由 `TaskChangeBus` 触发；
- 通知动作完成后由任务写入再次触发。

对账先取消已知旧 reminderId，再读取 SQLite、生成未来计划并重新登记。没有任务修改
时不会在前台反复弹授权框。

## 6. 深链

代理提醒 `WantAgent` 携带：

```text
qh_task_id=<series task id>
qh_occurrence_date=<original repeat date or empty>
```

`EntryAbility.onCreate` / `onNewWant` 把 Want 存入 `ReminderLaunchIntents`。
根页面初始化完成后读取并构造：

- 普通任务：`taskId`；
- 重复实例：`taskId::originalDate`。

任务编辑器据此读取 series + `repeatOccurrence`，不会把实例误当成独立数据库行。

## 7. 授权与错误

首次保存带提醒的任务且通知未开启时，只请求一次
`notificationManager.requestEnableNotification(context)`。后续检查：

| 条件 | 行为 |
| --- | --- |
| 用户拒绝或仍未开启 | 保存任务和提醒 JSON，显示中文 Snackbar，不重复弹框 |
| `1700001` | 提示开启通知 |
| `1700002` | 记录 `getAllValidReminders()` 数量，提示系统未开放或达到上限 |
| `201` / `801` | 提示当前设备不支持代理提醒，数据保留 |
| 其他错误 | 提示登记失败，等待下一次前台/任务变更对账 |

应用不会无限重试，也不会因为提醒失败阻断本地任务保存。

## 8. 自动测试

```bash
cd harmony
hvigorw test --mode module -p product=default \
  -p module=entry@default --no-daemon
```

2026-11-17 结果：73 个 Hypium 用例全部通过。提醒相关覆盖：

- 两个以上提醒和 `scheduleTime` 去重；
- 已过期槽位跳过；
- 重复任务未来首次；
- 完成、跳过、实例改期后重排；
- 删除/完成任务清理；
- 32 条/任务与 128 条/全局上限；
- 固定时钟和 UTC offset；
- 未来稍后提醒保留与编辑后清理；
- 通知 Want 参数到任务深链；
- 10 分钟 snooze 计划。

## 9. 设备实测

设备：`127.0.0.1:15556`，`qinghui_parity_390`，API 26 模拟器。

执行：

```bash
cd harmony
export QH_HDC_TARGET=127.0.0.1:15556
python3 scripts/verify-reminders.py
```

实测时间：2026-11-17 12:31–12:32（Asia/Shanghai）。

已验证：

1. 全新安装后首次保存带提醒任务出现通知授权弹窗；
2. 点击允许后 `isNotificationEnabled()` 返回开启，代理提醒调用不再被
   `1700001` 阻断；
3. `publishReminder` 返回 `1700002`；
4. 同一时刻 `getAllValidReminders()` 数量为 `0`；
5. 页面显示清晰的系统控制限制中文状态，任务仍成功写入 SQLite；
6. 使用同一 Want 参数冷启动，能够打开对应任务编辑器。

关键日志：

```text
Reminder reconcile: tasks=1 plans=1
Reminder publish failed: 1700002 The number of reminders exceeds the limit.
Reminder capacity rejected: valid=0
```

## 10. 未验证项

当前模拟器不在代理提醒系统控制名单中，`valid=0` 与官方约束一致。因此以下项目
不能标记为设备已通过：

1. 1–2 分钟后通知按时出现；
2. 通知标题和通知中心正文；
3. 通知点击的真实系统入口；
4. `稍后 10 分钟` 系统动作与重新登记；
5. `完成` 动作写回普通任务或重复实例；
6. 修改时间后旧通知不触发；
7. 删除任务后系统提醒取消；
8. 重复任务完成本次后下一次实例提醒。

其中 3 已用同参数冷启动验证应用侧路由；4–8 的计划、状态写入和清理语义已由
Hypium 纯逻辑覆盖，但不能替代获批设备上的系统验收。

证据：

- `evidence/reminders/notification-permission.png`
- `evidence/reminders/agent-reminder-blocked.png`
- `evidence/reminders/deeplink-task-open.png`
- `evidence/reminders/reminder-hilog.txt`
- `evidence/reminders/reminder-report.json`

后续需要：

1. 在进入代理提醒控制名单的 HarmonyOS 真机重复执行设备脚本；
2. 对 7 条通知动作路径逐项采集截图、日志和 SQLite 结果；
3. 验证系统时间/时区变化后的全量对账；
4. 如需可靠自定义“完成”按钮，等待系统开放更细粒度动作类型，或调整为通知内
   打开任务完成页的交互，不能伪造系统私有动作。
