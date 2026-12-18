# ADR 0003：提醒、卡片与文件选择器的原生边界

- 状态：已接受
- 日期：2026-12-19

## 提醒

Dart 的 `ReminderPlanner` 计算完整且已展开的提醒计划，原生层只登记和返回结果。

- Android 用 `AlarmManager` 和本地通知渠道，完成/稍后写入不可变命令文件。
- iOS 用 `UNUserNotificationCenter` 与通知动作，命令写入 Application Support。
- 应用恢复时先读取命令；任务事务与 `command_receipts` 提交后才确认并删除原生命令文件。
- 重复任务按 occurrence 生成提醒；不重复任务只投影未来 60 天。系统未授权或未进入厂商控制名单时，结果只是未登记，不改变本地任务。

## 桌面卡片

- Android `TodayTasksWidgetProvider` 只读取 Dart 发布的只读 JSON 快照，最多显示四件今天/逾期任务。
- 卡片完成动作写同一命令收件箱，并先在卡片快照显示完成；Dart 消费后以数据库结果为准。
- iOS 先把快照放入 UserDefaults，WidgetKit 扩展尚未接入；鸿蒙 Form Kit 尚未接入。它们不能直接打开业务 SQLite。

## 文件

Android 使用 Storage Access Framework，iOS 使用 `UIDocumentPickerViewController` 处理 JSON 备份。备份度量为 25 MB，导入前先完整解析并展示任务数，再执行合并。扩展名和 MIME 只作选择提示，最终以内容格式校验。

## 限制

系统提醒与数据库提交不能形成原子事务；原生通知取消失败时由代次/当前任务版本和 Dart 收敛补偿。设备被锁时凭据不可读，后台应延后而非降低保护等级。上述原生代码已编译，但未在本轮启动设备验收。
