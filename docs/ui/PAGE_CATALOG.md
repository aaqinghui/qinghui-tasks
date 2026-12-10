# 页面目录

> 由 `python3 tools/generate_page_catalog.py` 从 `design/parity/presentations.json`、
> `actions.json` 和 `interaction-journeys.json` 生成。不要手改；新增页面或动作先改注册表。
> 场景没有登记动作时，页面卡会明确写出“尚未登记”，这本身就是待补的契约。

当前覆盖 **39 个场景**、**64 个动作**。

其中 **17 个场景尚未登记动作**：`agenda`、`caldisplay`、`calendar`、`calmenu`、`confirm`、`controls`、`drawer`、`inbox`、`matrix`、`menu`、`search`、`settings`、`today`、`todaymenu`、`upcoming`、`widget`、`year`。
这些页面卡只说明宿主和返回，不能当作完整按钮清单；新增或改版前先补 `design/parity/actions.json`。

## 状态矩阵

每个页面在收口时按同一组数据核对：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条。

## account

- 呈现：`formDialog`
- Android：main/java/com/qinghui/tasks/SettingsShellHost.kt、QhSyncServerSettings
- Harmony：pages/Index.ets、SyncSettingsPage
- 入口/返回检查：source=触发动作和已有值；firstFrame=正文与动作区一次出现；waiting=慢响应或保存中所见；applied=同一次提交只执行一次；returned=取消或返回原入口

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `account.firstLoginMerge` | 清辉服务器 → 登录后选择本机任务处理方式 | `choiceDialog` | design/QhSyncSettings.kt#QhSyncServerSettings -> if (firstLoginMergePrompt != null) { -> QhFirstLoginMergeDialog(<br>design/QhSyncSettings.kt#QhFirstLoginMergeDialog -> QhAlertDialog( | pages/SyncSettingsPage.ets#SyncSettingsPage.submitAuth -> if (result.requiresFirstLoginMerge) { -> this.firstLoginMergeOpen = true<br>pages/SyncSettingsPage.ets#SyncSettingsPage.build -> this.firstLoginMergeOpen || this.switchConfirmOpen || this.logoutConfirmOpen || this.offlineLogoutConfirmOpen || this.offlineSwitchConfirmOpen || this.backupConfirmOpen) { -> this.dialogs()<br>pages/SyncSettingsPage.ets#SyncSettingsPage.dialogs -> if (this.firstLoginMergeOpen) { -> QhDialog({ -> title: |
| `account.logoutConfirm` | 清辉服务器 → 退出前确认 | `choiceDialog` | design/QhSyncSettings.kt#QhSyncServerSettings -> logoutConfirmOpen) { -> QhConfirmDialog(<br>design/QhManagementDialogs.kt#QhConfirmDialog -> QhAlertDialog( | pages/SyncSettingsPage.ets#SyncSettingsPage.dialogs -> if (this.logoutConfirmOpen) { -> QhDialog({ -> title: QhInteractionRules.accountLogoutConfirmTitle |
| `account.offlineLogout` | 清辉服务器 → 旧服务器不可用时退出 | `choiceDialog` | sync/SyncController.kt#logoutHttpAccount -> offlineAccountSyncFailure(OfflineAccountAction.Logout<br>sync/SyncController.kt#forceLogoutHttpAccount -> clearLocalAccountData(requireSynced = false)<br>design/QhSyncSettings.kt#QhSyncServerSettings -> offlineAccountAction != null) { -> QhConfirmDialog(<br>design/QhManagementDialogs.kt#QhConfirmDialog -> QhAlertDialog( | pages/SyncSettingsPage.ets#SyncSettingsPage.confirmLogout -> result.requiresOfflineLogoutConfirmation) { -> this.offlineLogoutConfirmOpen = true<br>pages/SyncSettingsPage.ets#SyncSettingsPage.confirmOfflineLogout -> SyncEngine.shared().forceLogout()<br>pages/SyncSettingsPage.ets#SyncSettingsPage.build -> this.offlineLogoutConfirmOpen || this.offlineSwitchConfirmOpen<br>pages/SyncSettingsPage.ets#SyncSettingsPage.dialogs -> if (this.offlineLogoutConfirmOpen) { -> QhDialog({ -> title: QhInteractionRules.accountOfflineLogoutTitle |
| `account.offlineSwitch` | 清辉服务器 → 旧服务器不可用时切换账号 | `choiceDialog` | sync/SyncController.kt#authenticateHttp -> offlineAccountSyncFailure(OfflineAccountAction.Switch<br>sync/SyncController.kt#authenticateHttp -> pendingOfflineSwitch = PendingOfflineSwitch(<br>sync/SyncController.kt#confirmOfflineAccountSwitch -> clearLocalAccountData(requireSynced = false)<br>sync/SyncController.kt#confirmOfflineAccountSwitch -> applyAuthenticatedSession(<br>design/QhSyncSettings.kt#QhSyncServerSettings -> offlineAccountAction != null) { -> QhConfirmDialog(<br>design/QhManagementDialogs.kt#QhConfirmDialog -> QhAlertDialog( | pages/SyncSettingsPage.ets#SyncSettingsPage.confirmSwitchAccount -> result.requiresOfflineSwitchConfirmation) { -> this.offlineSwitchConfirmOpen = true<br>pages/SyncSettingsPage.ets#SyncSettingsPage.confirmOfflineSwitch -> SyncEngine.shared().confirmOfflineSwitch()<br>pages/SyncSettingsPage.ets#SyncSettingsPage.build -> this.offlineSwitchConfirmOpen || this.backupConfirmOpen<br>pages/SyncSettingsPage.ets#SyncSettingsPage.dialogs -> if (this.offlineSwitchConfirmOpen) { -> QhDialog({ -> title: QhInteractionRules.accountOfflineSwitchTitle |
| `account.switchConfirm` | 清辉服务器 → 切换账号前确认 | `choiceDialog` | design/QhSyncSettings.kt#QhSyncServerSettings -> switchConfirmOpen) { -> QhConfirmDialog(<br>design/QhManagementDialogs.kt#QhConfirmDialog -> QhAlertDialog( | pages/SyncSettingsPage.ets#SyncSettingsPage.submitAuth -> result.requiresSwitchConfirmation) { -> this.switchConfirmOpen = true<br>pages/SyncSettingsPage.ets#SyncSettingsPage.dialogs -> if (this.switchConfirmOpen) { -> QhDialog({ -> title: QhInteractionRules.accountSwitchConfirmTitle |
| `settings.account` | 设置 → 清辉服务器 | `formDialog` | SettingsShellHost.kt#SettingsShellHost -> if (navigation.httpServerVisible) { -> QhSyncServerSettings(<br>design/QhSyncSettings.kt#QhSyncServerSettings -> QhAlertDialog( | pages/Index.ets#Index.settingsHome -> if (route === 'sync' || route === 'account') { -> this.settingsForm = route<br>pages/SyncSettingsPage.ets#SyncSettingsPage.providers -> this.section = 'account'<br>pages/Index.ets#Index.build -> if (this.settingsForm.length > 0) { -> SyncSettingsPage(<br>pages/SyncSettingsPage.ets#SyncSettingsPage.build -> if (this.section === 'account') { -> QhFormHost({ -> presentation: 'dialog' |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## agenda

- 呈现：`inline`
- Android：main/java/com/qinghui/tasks/CalendarPage.kt、QhTaskRow
- Harmony：components/CalendarWorkspace.ets、QhCalendarListView
- 入口/返回检查：source=父页面、选中项与滚动；held=可直接拖动时的中间位置；settled=更新后的内容和结果；returned=关闭或退出局部状态后恢复父页

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| — | 尚未登记动作；先补 `design/parity/actions.json` | — | — | — |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## appearance

- 呈现：`childPage`
- Android：main/java/com/qinghui/tasks/SettingsShellHost.kt、AppearanceSettingsScreen
- Harmony：pages/Index.ets、AppearancePage
- 入口/返回检查：source=实际父页与触发控件；firstFrame=新页的标题、正文和安全区；held=手势中页面位移；cancelled=撤回仍留在子页；returned=原来源、焦点与滚动恢复

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `settings.appearance.accent` | 外观 → 页面与控件 → 强调色 | `formDialog` | appearance/AppearanceSettingsScreen.kt#AccentEditor -> QhAlertDialog( | pages/AppearancePage.ets#AppearancePage.build -> this.accentEditor()<br>pages/AppearancePage.ets#AppearancePage.accentEditor -> QhFormHost({ -> presentation: 'dialog' |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## archive

- 呈现：`childPage`
- Android：main/java/com/qinghui/tasks/MainActivity.kt、CompletedTasksArchiveScreen
- Harmony：pages/Index.ets、CompletedArchivePage
- 入口/返回检查：source=实际父页与触发控件；firstFrame=新页的标题、正文和安全区；held=手势中页面位移；cancelled=撤回仍留在子页；returned=原来源、焦点与滚动恢复

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `task.archive.quickActions` | 已完成归档 → 长按快捷操作 | `inputSheet` | CompletedTasksArchiveScreen.kt#CompletedTasksArchiveScreen -> onQuickActions =<br>MainActivity.kt#QinghuiApp -> TaskQuickActionsSheet(<br>TaskQuickActionsSheet.kt#TaskQuickActionsSheet -> QhBottomFormHost( | pages/CompletedArchivePage.ets#CompletedArchivePage.build -> onQuickActions:<br>pages/Index.ets#Index.quickActions -> TaskQuickActionsSheet(<br>components/TaskQuickActionsSheet.ets#TaskQuickActionsSheet.build -> QhFormHost({ -> presentation: 'sheet' |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## assistant

- 呈现：`mainTab`
- Android：main/java/com/qinghui/tasks/MainActivity.kt、AgentPage
- Harmony：pages/Index.ets、AgentPage
- 入口/返回检查：source=原分区和滚动位置；firstFrame=单一选中态、正文即时切换；restored=切回来源保留位置

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `agent.approval` | 助手写工具 → 审批面板 | `inputSheet` | AgentPage.kt#AgentPage -> if (pageActive && subPage == null) { -> AgentApprovalSheet(<br>AgentApprovalSheet.kt#AgentApprovalSheet -> QhBottomFormHost( | components/AgentPage.ets#AgentPage.openApprovalWindow -> this.approvalWindow.show(<br>components/QhDialogWindow.ets#QhDialogWindow.show -> openCustomDialog( |
| `agent.history` | 助手 → 更多 → 会话历史 | `assistantPage` | AgentPage.kt#AgentPage -> if (subPage == AgentSubPage.History) { -> AgentHistoryPage(<br>AgentHistoryPage.kt#AgentHistoryPage -> QhAssistantPage { | components/AgentPage.ets#AgentPage.subPageHost -> this.historyPageHost()<br>components/AgentHistoryPage.ets#AgentHistoryPage.build -> QhAssistantPage({ |
| `agent.messageMenu` | 助手消息 → 长按复制或选择文本 | `inputSheet` | AgentPage.kt#AgentPage -> contextMessage?.let { -> QhContextMenu(<br>design/QhContextMenu.kt#QhContextMenu -> QhBottomFormHost( | components/AgentPage.ets#AgentPage.openContextMenu -> this.contextWindow.show(<br>components/QhDialogWindow.ets#QhDialogWindow.show -> openCustomDialog( |
| `agent.prompts` | 助手 → 更多 → 自定义提示词管理 | `assistantPage` | AgentPage.kt#AgentPage -> if (subPage == AgentSubPage.Prompts) { -> AgentPromptManagerPage(<br>AgentPromptPages.kt#AgentPromptManagerPage -> QhAssistantPage { | components/AgentPage.ets#AgentPage.subPageHost -> AgentPromptManagerPage({<br>components/AgentPromptPages.ets#AgentPromptManagerPage.build -> QhAssistantPage({ |
| `agent.providers` | 助手设置 → 提供商 | `assistantPage` | AgentPage.kt#AgentPage -> if (subPage == AgentSubPage.Providers) { -> AgentProviderSettingsPage(<br>AgentProviderSettingsPage.kt#AgentProviderSettingsPage -> QhAssistantPage { | components/AgentPage.ets#AgentPage.subPageHost -> this.providerSettingsHost()<br>components/AgentProviderSettingsPage.ets#AgentProviderSettingsPage.build -> QhAssistantPage({ |
| `agent.providersAdd` | 助手设置 → 提供商 → 添加提供商 | `inputSheet` | AgentProviderSettingsPage.kt#AgentAddProviderSheet -> QhBottomFormHost( | components/AgentProviderSettingsPage.ets#AgentProviderSettingsPage.addProviderSheet -> QhFormHost({presentation:'sheet' |
| `agent.settings` | 助手 → 助手设置 | `assistantPage` | AgentPage.kt#AgentPage -> if (subPage == AgentSubPage.Settings) { -> AgentAssistantSettingsPage(<br>AgentAssistantSettingsPage.kt#AgentAssistantSettingsPage -> QhAssistantPage { | components/AgentPage.ets#AgentPage.subPageHost -> AgentAssistantSettingsPage({<br>components/AgentAssistantSettingsPage.ets#AgentAssistantSettingsPage.build -> QhAssistantPage({ |
| `agent.systemPrompt` | 助手 → 更多 → 自定义系统提示词 | `assistantPage` | AgentPage.kt#AgentPage -> if (subPage == AgentSubPage.SystemPrompt) { -> AgentSystemPromptPage(<br>AgentSystemPromptPage.kt#AgentSystemPromptPage -> QhAssistantPage { | components/AgentPage.ets#AgentPage.subPageHost -> AgentSystemPromptPage({<br>components/AgentSystemPromptPage.ets#AgentSystemPromptPage.build -> QhAssistantPage({ |
| `agent.tools` | 助手 → 更多 → 工具管理 | `assistantPage` | AgentPage.kt#AgentPage -> if (subPage == AgentSubPage.Tools) { -> AgentToolSettingsPage(<br>AgentToolSettingsPage.kt#AgentToolSettingsPage -> QhAssistantPage { | components/AgentPage.ets#AgentPage.subPageHost -> AgentToolSettingsPage({<br>components/AgentToolSettingsPage.ets#AgentToolSettingsPage.build -> QhAssistantPage({ |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## backup

- 呈现：`formDialog`
- Android：main/java/com/qinghui/tasks/SettingsShellHost.kt、QhS3Settings
- Harmony：pages/SyncSettingsPage.ets、S3SettingsPage
- 入口/返回检查：source=触发动作和已有值；firstFrame=正文与动作区一次出现；waiting=慢响应或保存中所见；applied=同一次提交只执行一次；returned=取消或返回原入口

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `settings.s3` | 设置 → S3 存储 | `formDialog` | SettingsShellHost.kt#SettingsShellHost -> if (navigation.s3Visible) { -> QhS3Settings(<br>design/QhSyncSettings.kt#QhS3Settings -> QhAlertDialog( | pages/Index.ets#Index.settingsHome -> if (route === 'sync' || route === 'account') { -> this.settingsForm = route<br>pages/SyncSettingsPage.ets#SyncSettingsPage.providers -> this.section = 's3'<br>pages/Index.ets#Index.build -> if (this.settingsForm.length > 0) { -> SyncSettingsPage(<br>pages/SyncSettingsPage.ets#SyncSettingsPage.build -> if (this.section === 's3') { -> S3SettingsPage(<br>pages/S3SettingsPage.ets#S3SettingsPage.build -> QhFormHost({ -> presentation: 'dialog' |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## board

- 呈现：`inline`
- Android：main/java/com/qinghui/tasks/MainActivity.kt、ProjectBoard
- Harmony：pages/Index.ets、TaskBoardView
- 入口/返回检查：source=父页面、选中项与滚动；held=可直接拖动时的中间位置；settled=更新后的内容和结果；returned=关闭或退出局部状态后恢复父页

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `board.move` | 看板 → 移动列 | `formDialog` | ProjectBoard.kt#ProjectBoard -> choosing?.let { -> QhAlertDialog( | components/TaskBoardView.ets#TaskBoardView.build -> if (this.picked !== undefined) { -> QhFormHost({ presentation: 'dialog' |
| `board.series` | 看板 → 移动重复任务 | `choiceDialog` | ProjectBoard.kt#ProjectBoard -> repeating?.let { -> QhAlertDialog( | components/TaskBoardView.ets#TaskBoardView.build -> if (this.confirming !== undefined && !this.chooseDate) { -> QhFormHost({ -> presentation: 'dialog' |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## caldisplay

- 呈现：`menu`
- Android：main/java/com/qinghui/tasks/design/QhCalendarPageHeader.kt、QhCalendarOverflowMenu
- Harmony：components/QhCalendarHeader.ets、QhMenu
- 入口/返回检查：source=菜单对应记录与触发按钮；firstFrame=菜单的锚点与点按区域；selected=只作用于所选记录；returned=关闭后焦点和原选择

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| — | 尚未登记动作；先补 `design/parity/actions.json` | — | — | — |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## calendar

- 呈现：`inline`
- Android：main/java/com/qinghui/tasks/design/QhCalendarMonthPager.kt、QhCalendarMonthPage
- Harmony：components/CalendarMonthView.ets、QhCalendarMonthGrid
- 入口/返回检查：source=父页面、选中项与滚动；held=可直接拖动时的中间位置；settled=更新后的内容和结果；returned=关闭或退出局部状态后恢复父页

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| — | 尚未登记动作；先补 `design/parity/actions.json` | — | — | — |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## calmenu

- 呈现：`menu`
- Android：main/java/com/qinghui/tasks/design/QhCalendarPageHeader.kt、QhCalendarOverflowMenu
- Harmony：components/QhCalendarHeader.ets、QhMenu
- 入口/返回检查：source=菜单对应记录与触发按钮；firstFrame=菜单的锚点与点按区域；selected=只作用于所选记录；returned=关闭后焦点和原选择

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| — | 尚未登记动作；先补 `design/parity/actions.json` | — | — | — |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## confirm

- 呈现：`choiceDialog`
- Android：main/java/com/qinghui/tasks/QhTaskEditor.kt、AlertDialog
- Harmony：pages/TaskEditorPage.ets、QhDialog
- 入口/返回检查：source=初始确认目标或选择值；firstFrame=标题与可执行动作；applied=单次确认的结果；returned=取消或系统返回保持旧值

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| — | 尚未登记动作；先补 `design/parity/actions.json` | — | — | — |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## conflict

- 呈现：`choiceDialog`
- Android：main/java/com/qinghui/tasks/SettingsShellHost.kt、QhSyncConflictDialog
- Harmony：pages/SyncSettingsPage.ets、QhFormHost
- 入口/返回检查：source=初始确认目标或选择值；firstFrame=标题与可执行动作；applied=单次确认的结果；returned=取消或系统返回保持旧值

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `settings.conflicts` | 设置 → 同步冲突 | `choiceDialog` | SettingsShellHost.kt#SettingsShellHost -> if (navigation.conflictsVisible) { -> QhSyncConflictDialog(<br>design/QhSyncSettings.kt#QhSyncConflictDialog -> QhAlertDialog( | pages/Index.ets#Index.settingsHome -> if (route === 'sync' || route === 'account') { -> this.settingsForm = route<br>pages/SyncSettingsPage.ets#SyncSettingsPage.syncFields -> this.section = 'conflicts'<br>pages/Index.ets#Index.build -> if (this.settingsForm.length > 0) { -> SyncSettingsPage(<br>pages/SyncSettingsPage.ets#SyncSettingsPage.build -> if (this.section === 'conflicts') { -> QhFormHost({ -> presentation: 'dialog' |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## controls

- 呈现：`gallery`
- Android：debug/java/com/qinghui/tasks/QhGalleryActivity.kt、QhButton
- Harmony：pages/Gallery.ets、QhButton
- 入口/返回检查：source=演示入口；settled=组件默认、选中及禁用状态

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| — | 尚未登记动作；先补 `design/parity/actions.json` | — | — | — |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## date

- 呈现：`choiceDialog`
- Android：main/java/com/qinghui/tasks/QuickDateTimeSheet.kt、QhDatePickerDialog
- Harmony：components/QuickAddDateTimeSheet.ets、QhDatePickerDialog
- 入口/返回检查：source=初始确认目标或选择值；firstFrame=标题与可执行动作；applied=单次确认的结果；returned=取消或系统返回保持旧值

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `schedule.date` | 排期 → 选择日期 | `choiceDialog` | QuickDateTimeSheet.kt#QuickDateTimeSheet -> QhDatePickerDialog( | components/QuickAddDateTimeSheet.ets#QuickAddDateTimeSheet.build -> QhDatePickerDialog( |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## drawer

- 呈现：`drawer`
- Android：main/java/com/qinghui/tasks/MainActivity.kt、DrawerNavigationHost
- Harmony：pages/Index.ets、TaskDrawer
- 入口/返回检查：source=原任务主页；held=侧栏、正文和遮罩同进度；cancelled=回拖取消位置；settled=点范围后的主页；returned=系统返回正确层级

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| — | 尚未登记动作；先补 `design/parity/actions.json` | — | — | — |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## editor

- 呈现：`taskDetail`
- Android：main/java/com/qinghui/tasks/TaskEditorHost.kt、QhTaskEditor
- Harmony：pages/Index.ets、TaskEditorPage
- 入口/返回检查：source=对象标识与来源位置；firstFrame=阅读首帧和初始高度；entering=背景原位变暗，白卡独立移动；held=手指按住时的高度；saving=保存中的返回和输入；returned=最上层先退，来源仍处于原状态

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `task.edit.checklist` | 编辑 → 待办 | `inputSheet` | QhTaskEditor.kt#QhTaskEditor -> if (showChecklistEditor) { -> QuickChecklistSheet(<br>QuickChecklistSheet.kt#QuickChecklistSheet -> QhBottomFormHost( | pages/TaskEditorPage.ets#TaskEditorPage.build -> if (this.showChecklist) { -> QhChecklistSheet(<br>components/QhChecklistSheet.ets#QhChecklistSheet.build -> QhFormHost({ -> presentation: 'sheet' |
| `task.edit.schedule` | 编辑 → 安排日期和时间 | `inputSheet` | QhTaskEditor.kt#QhTaskEditor -> if (showSchedule) { -> QuickDateTimeSheet(<br>QuickDateTimeSheet.kt#QuickDateTimeSheet -> QhBottomFormHost( | pages/TaskEditorPage.ets#TaskEditorPage.build -> if (this.showSchedule) { -> QuickAddDateTimeSheet(<br>components/QuickAddDateTimeSheet.ets#QuickAddDateTimeSheet.build -> QhFormHost({ -> presentation: 'sheet' |
| `task.edit.showLink` | 编辑 → 网页链接 | `formDialog` | QhTaskEditorAdvanced.kt#QhTaskEditorAdvancedContent -> if (showLink) { -> QhAlertDialog( | pages/TaskEditorPage.ets#TaskEditorPage.build -> if (this.showReminders || this.showLink) { -> QhFormHost({ presentation: 'dialog' |
| `task.edit.showReminders` | 编辑 → 提醒 | `formDialog` | QhTaskEditorAdvanced.kt#QhTaskEditorAdvancedContent -> if (showReminders) { -> QhAlertDialog( | pages/TaskEditorPage.ets#TaskEditorPage.build -> if (this.showReminders || this.showLink) { -> QhFormHost({ presentation: 'dialog' |
| `task.field.board-column` | 任务属性 → 看板列 | `menu` | QhTaskEditorAdvanced.kt#QhTaskEditorAdvancedContent -> "看板列"<br>QhTaskEditorAdvanced.kt#AttributeChoiceRow -> QhDropdownMenu(expanded = expanded | pages/TaskEditorPage.ets#TaskEditorPage.advancedBody -> QhMenu({ triggerId: 'task-detail-board-column' |
| `task.field.category` | 任务属性 → 分类 | `menu` | QhTaskEditorAdvanced.kt#QhTaskEditorAdvancedContent -> "分类"<br>QhTaskEditorAdvanced.kt#AttributeChoiceRow -> QhDropdownMenu(expanded = expanded | pages/TaskEditorPage.ets#TaskEditorPage.advancedBody -> QhMenu({ triggerId: 'task-detail-category' |
| `task.field.parent` | 任务属性 → 上级任务 | `menu` | QhTaskEditorAdvanced.kt#QhTaskEditorAdvancedContent -> "上级任务"<br>QhTaskEditorAdvanced.kt#AttributeChoiceRow -> QhDropdownMenu(expanded = expanded | pages/TaskEditorPage.ets#TaskEditorPage.advancedBody -> QhMenu({ triggerId: 'task-detail-parent' |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## external

- 呈现：`childPage`
- Android：main/java/com/qinghui/tasks/ExternalCalendarPageHost.kt、ExternalCalendarScreen
- Harmony：pages/Index.ets、ExternalCalendarPage
- 入口/返回检查：source=实际父页与触发控件；firstFrame=新页的标题、正文和安全区；held=手势中页面位移；cancelled=撤回仍留在子页；returned=原来源、焦点与滚动恢复

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `external.editColor` | 外部日历 → 编辑来源颜色 | `choiceDialog` | ExternalCalendarScreen.kt#ExternalCalendarScreen -> onEditColor = { editingColor = subscription }<br>ExternalCalendarScreen.kt#ExternalCalendarScreen -> if (colorTarget != null) { -> ExternalCalendarColorDialog(<br>ExternalCalendarScreen.kt#ExternalCalendarColorDialog -> QhAlertDialog( | components/ExternalCalendarSubscriptionCard.ets#ExternalCalendarSubscriptionCard.build -> onTap: this.onEdit<br>pages/ExternalCalendarPage.ets#ExternalCalendarPage.subscriptionList -> onEdit: () => { this.colorEditTarget = subscription; }<br>pages/ExternalCalendarPage.ets#ExternalCalendarPage.build -> if (this.colorEditTarget !== undefined) { -> QhContentDialog( |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## filter

- 呈现：`inputSheet`
- Android：main/java/com/qinghui/tasks/MainActivity.kt、CalendarFilterSheet
- Harmony：pages/Index.ets、ContextFilterSheet
- 入口/返回检查：source=业务草稿与实际来源；entering=遮罩位置和面板初始运动；keyboard=可见输入行与面板位置；applied=应用结果已回到父草稿；returned=子层逐层返回，取消保留原值

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `calendar.filter` | 日历与矩阵筛选 | `inputSheet` | MainActivity.kt#QinghuiApp -> CalendarFilterSheet(<br>CalendarFilterSheet.kt#CalendarFilterSheet -> QhBottomFormHost( -> dismissOnBackdrop = false | pages/Index.ets#Index.mainShell -> ContextFilterSheet(<br>components/ContextFilterSheet.ets#ContextFilterSheet.build -> QhFormHost({ -> presentation: 'sheet' |
| `task.filter` | 任务筛选 | `inputSheet` | MainActivity.kt#QinghuiApp -> TaskFilterSheet(<br>TaskFilterUi.kt#TaskFilterSheet -> QhBottomFormHost( -> dismissOnBackdrop = false | pages/Index.ets#Index.mainShell -> TaskFilterSheet(<br>components/TaskFilterSheet.ets#TaskFilterSheet.build -> QhFormHost({ -> presentation: 'sheet' |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## inbox

- 呈现：`taskHome`
- Android：main/java/com/qinghui/tasks/MainActivity.kt、TaskPageContent
- Harmony：pages/Index.ets、TaskListView
- 入口/返回检查：source=从侧栏点实际范围；settled=选中项、标题、结果对应；returned=系统返回落点；restored=重开后所选范围

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| — | 尚未登记动作；先补 `design/parity/actions.json` | — | — | — |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## manage

- 呈现：`childPage`
- Android：main/java/com/qinghui/tasks/MainActivity.kt、WorkspaceManagementScreen
- Harmony：pages/Index.ets、TaskManagementPage
- 入口/返回检查：source=实际父页与触发控件；firstFrame=新页的标题、正文和安全区；held=手势中页面位移；cancelled=撤回仍留在子页；returned=原来源、焦点与滚动恢复

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `manage.create.category` | 管理 → 新建分类 | `formDialog` | MainActivity.kt#QinghuiApp -> onCreateCategory = { -> showNewCategory = true<br>MainActivity.kt#QinghuiApp -> QhNewCategoryDialog(<br>design/QhManagementDialogs.kt#QhNewCategoryDialog -> QhAlertDialog( | pages/TaskManagementPage.ets#TaskManagementPage.openCreate -> this.editorOpen = true<br>pages/TaskManagementPage.ets#TaskManagementPage.build -> ManagementEditorSheet(<br>components/ManagementEditorSheet.ets#ManagementEditorSheet.build -> QhFormHost({ -> presentation: 'dialog' |
| `manage.create.project` | 管理 → 新建清单 | `formDialog` | MainActivity.kt#QinghuiApp -> onCreateProject = { -> showNewProject = true<br>MainActivity.kt#QinghuiApp -> QhNewProjectDialog(<br>design/QhManagementDialogs.kt#QhNewProjectDialog -> QhAlertDialog( | pages/TaskManagementPage.ets#TaskManagementPage.openCreate -> this.editorOpen = true<br>pages/TaskManagementPage.ets#TaskManagementPage.build -> ManagementEditorSheet(<br>components/ManagementEditorSheet.ets#ManagementEditorSheet.build -> QhFormHost({ -> presentation: 'dialog' |
| `manage.create.tag` | 管理 → 新增标签 | `formDialog` | WorkspaceManagementScreen.kt#WorkspaceManagementScreen -> addingTagProject?.let { -> QhTagNameDialog(<br>design/QhManagementDialogs.kt#QhTagNameDialog -> QhAlertDialog( | pages/TaskManagementPage.ets#TaskManagementPage.openAddTag -> this.editorOpen = true<br>pages/TaskManagementPage.ets#TaskManagementPage.build -> ManagementEditorSheet(<br>components/ManagementEditorSheet.ets#ManagementEditorSheet.build -> QhFormHost({ -> presentation: 'dialog' |
| `manage.edit.category` | 管理 → 编辑分类 | `formDialog` | MainActivity.kt#QinghuiApp -> onEditCategory = { -> editingCategory = it<br>MainActivity.kt#QinghuiApp -> QhEditCategoryDialog(<br>design/QhManagementDialogs.kt#QhEditCategoryDialog -> QhAlertDialog( | pages/TaskManagementPage.ets#TaskManagementPage.openEditCategory -> this.editorOpen = true<br>pages/TaskManagementPage.ets#TaskManagementPage.build -> ManagementEditorSheet(<br>components/ManagementEditorSheet.ets#ManagementEditorSheet.build -> QhFormHost({ -> presentation: 'dialog' |
| `manage.edit.project` | 管理 → 编辑清单 | `formDialog` | MainActivity.kt#QinghuiApp -> onEditProject = { -> editingProject = it<br>MainActivity.kt#QinghuiApp -> QhEditProjectDialog(<br>design/QhManagementDialogs.kt#QhEditProjectDialog -> QhAlertDialog( | pages/TaskManagementPage.ets#TaskManagementPage.openEditProject -> this.editorOpen = true<br>pages/TaskManagementPage.ets#TaskManagementPage.build -> ManagementEditorSheet(<br>components/ManagementEditorSheet.ets#ManagementEditorSheet.build -> QhFormHost({ -> presentation: 'dialog' |
| `manage.edit.tag` | 管理 → 重命名标签 | `formDialog` | WorkspaceManagementScreen.kt#WorkspaceManagementScreen -> editingTag?.let { -> QhTagNameDialog(<br>design/QhManagementDialogs.kt#QhTagNameDialog -> QhAlertDialog( | pages/TaskManagementPage.ets#TaskManagementPage.openEditTag -> this.editorOpen = true<br>pages/TaskManagementPage.ets#TaskManagementPage.build -> ManagementEditorSheet(<br>components/ManagementEditorSheet.ets#ManagementEditorSheet.build -> QhFormHost({ -> presentation: 'dialog' |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## matrix

- 呈现：`mainTab`
- Android：main/java/com/qinghui/tasks/MainActivity.kt、MatrixBoard
- Harmony：pages/Index.ets、MatrixView
- 入口/返回检查：source=原分区和滚动位置；firstFrame=单一选中态、正文即时切换；restored=切回来源保留位置

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| — | 尚未登记动作；先补 `design/parity/actions.json` | — | — | — |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## menu

- 呈现：`menu`
- Android：main/java/com/qinghui/tasks/TaskPage.kt、TaskOverflowMenu
- Harmony：components/TaskPageHeader.ets、QhMenu
- 入口/返回检查：source=菜单对应记录与触发按钮；firstFrame=菜单的锚点与点按区域；selected=只作用于所选记录；returned=关闭后焦点和原选择

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| — | 尚未登记动作；先补 `design/parity/actions.json` | — | — | — |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## plan

- 呈现：`childPage`
- Android：main/java/com/qinghui/tasks/PlanningScreensHost.kt、DayPlanScreen
- Harmony：pages/Index.ets、DayPlanPage
- 入口/返回检查：source=实际父页与触发控件；firstFrame=新页的标题、正文和安全区；held=手势中页面位移；cancelled=撤回仍留在子页；returned=原来源、焦点与滚动恢复

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `plan.date` | 安排今天 → 选择重复实例日 | `choiceDialog` | DayPlanScreen.kt#DayPlanScreen -> if (repeats) occurrenceTask = task<br>DayPlanScreen.kt#DayPlanScreen -> QhDatePickerDialog( | pages/DayPlanPage.ets#DayPlanPage.choose -> if (supportsRepeatExpansion(task)) { -> this.choosingSeries = task<br>pages/DayPlanPage.ets#DayPlanPage.build -> QhDatePickerDialog( |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## quick

- 呈现：`inputSheet`
- Android：main/java/com/qinghui/tasks/MainActivity.kt、QuickAddDialog
- Harmony：pages/Index.ets、TaskQuickAddSheet
- 入口/返回检查：source=业务草稿与实际来源；entering=遮罩位置和面板初始运动；keyboard=可见输入行与面板位置；applied=应用结果已回到父草稿；returned=子层逐层返回，取消保留原值

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `task.create.checklist` | 快速录入 → 待办 | `inputSheet` | QuickAddDialog.kt#QuickAddDialog -> if (showChecklistEditor) { -> QuickChecklistSheet(<br>QuickChecklistSheet.kt#QuickChecklistSheet -> QhBottomFormHost( | components/TaskQuickAddSheet.ets#TaskQuickAddSheet.build -> if (this.showChecklistEditor) { -> QhChecklistSheet(<br>components/QhChecklistSheet.ets#QhChecklistSheet.build -> QhFormHost({ -> presentation: 'sheet' |
| `task.create.schedule` | 快速录入 → 安排日期和时间 | `inputSheet` | QuickAddDialog.kt#QuickAddDialog -> if (showDateTimeSheet) { -> QuickDateTimeSheet(<br>QuickDateTimeSheet.kt#QuickDateTimeSheet -> QhBottomFormHost( | components/TaskQuickAddSheet.ets#TaskQuickAddSheet.build -> if (this.showDateTimeSheet) { -> QuickAddDateTimeSheet(<br>components/QuickAddDateTimeSheet.ets#QuickAddDateTimeSheet.build -> QhFormHost({ -> presentation: 'sheet' |
| `task.new` | 任务／日历／快捷入口 → 快速录入 | `inputSheet` | MainActivity.kt#QinghuiApp -> QuickAddDialog(<br>QuickAddDialog.kt#QuickAddDialog -> QhBottomFormHost( | pages/Index.ets#Index.mainShell -> if (this.quickAddOpen) { -> TaskQuickAddSheet(<br>components/TaskQuickAddSheet.ets#TaskQuickAddSheet.build -> QhFormHost({ -> presentation: 'sheet' |
| `task.new.tag` | 快速录入 → 新建标签 | `formDialog` | QuickAddDialog.kt#QuickAddDialog -> if (showNewTagDialog) { -> QhAlertDialog( | components/TaskQuickAddSheet.ets#TaskQuickAddSheet.build -> QhProjectTagsDialog({ projectId: this.effectiveProjectId(), createOnly: true<br>components/QhProjectTagsDialog.ets#QhProjectTagsDialog.build -> QhFormHost({ -> presentation: 'dialog' |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## repeat

- 呈现：`inputSheet`
- Android：main/java/com/qinghui/tasks/QuickDateTimeSheet.kt、RepeatSettingsSheet
- Harmony：components/QuickAddDateTimeSheet.ets、RepeatSettingsSheet
- 入口/返回检查：source=业务草稿与实际来源；entering=遮罩位置和面板初始运动；keyboard=可见输入行与面板位置；applied=应用结果已回到父草稿；returned=子层逐层返回，取消保留原值

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `date.repeat` | 日期面板 → 重复 | `inputSheet` | QuickDateTimeSheet.kt#QuickDateTimeSheet -> RepeatSettingsSheet(<br>RepeatSettingsSheet.kt#RepeatSettingsSheet -> QhBottomFormHost( -> dismissOnBackdrop = true | components/QuickAddDateTimeSheet.ets#QuickAddDateTimeSheet.build -> RepeatSettingsSheet(<br>components/RepeatSettingsSheet.ets#RepeatSettingsSheet.build -> QhFormHost({ -> presentation: 'sheet' |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## review

- 呈现：`childPage`
- Android：main/java/com/qinghui/tasks/PlanningScreensHost.kt、WeeklyReviewScreen
- Harmony：pages/Index.ets、WeeklyReviewPage
- 入口/返回检查：source=实际父页与触发控件；firstFrame=新页的标题、正文和安全区；held=手势中页面位移；cancelled=撤回仍留在子页；returned=原来源、焦点与滚动恢复

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `review.date` | 每周回顾 → 改期 | `choiceDialog` | WeeklyReviewScreen.kt#WeeklyReviewScreen -> QhDatePickerDialog( | pages/WeeklyReviewPage.ets#WeeklyReviewPage.build -> QhDatePickerDialog( |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## search

- 呈现：`inlineSearch`
- Android：main/java/com/qinghui/tasks/MainActivity.kt、SearchInputAndScope
- Harmony：pages/Index.ets、QhInlineSearchBar
- 入口/返回检查：source=原页面、筛选与查询；settled=切范围只更新结果，两个区段均可点；returned=保留原范围或返回实际来源

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| — | 尚未登记动作；先补 `design/parity/actions.json` | — | — | — |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## settings

- 呈现：`childPage`
- Android：main/java/com/qinghui/tasks/MainActivity.kt、SettingsHome
- Harmony：pages/Index.ets、QhSettingsHome
- 入口/返回检查：source=实际父页与触发控件；firstFrame=新页的标题、正文和安全区；held=手势中页面位移；cancelled=撤回仍留在子页；returned=原来源、焦点与滚动恢复

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| — | 尚未登记动作；先补 `design/parity/actions.json` | — | — | — |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## sync

- 呈现：`formDialog`
- Android：main/java/com/qinghui/tasks/SettingsShellHost.kt、QhSyncSettings
- Harmony：pages/Index.ets、SyncSettingsPage
- 入口/返回检查：source=触发动作和已有值；firstFrame=正文与动作区一次出现；waiting=慢响应或保存中所见；applied=同一次提交只执行一次；returned=取消或返回原入口

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `settings.sync` | 设置 → 同步与备份 | `formDialog` | SettingsShellHost.kt#SettingsShellHost -> if (navigation.syncPanelVisible) { -> QhSyncSettings(<br>design/QhSyncSettings.kt#QhSyncSettings -> QhAlertDialog( | pages/Index.ets#Index.settingsHome -> if (route === 'sync' || route === 'account') { -> this.settingsForm = route<br>pages/Index.ets#Index.build -> if (this.settingsForm.length > 0) { -> SyncSettingsPage(<br>pages/SyncSettingsPage.ets#SyncSettingsPage.build -> QhFormHost({ presentation: 'dialog', page: 'sync' |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## templates

- 呈现：`childPage`
- Android：main/java/com/qinghui/tasks/PlanningScreensHost.kt、ListTemplateHost
- Harmony：pages/Index.ets、ListTemplatesPage
- 入口/返回检查：source=实际父页与触发控件；firstFrame=新页的标题、正文和安全区；held=手势中页面位移；cancelled=撤回仍留在子页；returned=原来源、焦点与滚动恢复

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `template.apply` | 模板库 → 套用并填写目标清单 | `inline` | ListTemplateScreen.kt#ListTemplateHost -> onClick = { applyingId = row.key.id }<br>ListTemplateScreen.kt#ListTemplateHost -> if (applying != null) { -> TemplateTargetForm( | pages/ListTemplatesPage.ets#ListTemplatesPage.beginApply -> this.template = template<br>pages/ListTemplatesPage.ets#ListTemplatesPage.build -> if (slot === 'target' && this.template !== undefined) { -> this.templateForm( |
| `template.browse` | 清单菜单 → 模板库 | `childPage` | MainActivity.kt#QinghuiApp -> onTemplates = if (ordinaryList) ({ templates.browsing = true<br>ListTemplateScreen.kt#ListTemplateHost -> PageTransition(<br>PageTransition.kt#PageTransition -> QhChildPageHost( | pages/Index.ets#Index.homeDestination -> onApplyTemplate: () => { this.pathStack.pushPathByName('templates'<br>pages/Index.ets#Index.childContent -> if (name === 'templates') { -> ListTemplatesPage(<br>pages/Index.ets#Index.pageMap -> NavDestination() { this.childContent(name, param) } |
| `template.save` | 清单菜单 → 保存为模板 | `formDialog` | MainActivity.kt#QinghuiApp -> onSaveTemplate = boardProject?.takeUnless { it.id == "inbox" }?.let { -> templates.sourceProject = project<br>ListTemplateScreen.kt#ListTemplateHost -> route.sourceProject?.let { -> TemplateNameAndDateDialog(<br>ListTemplateScreen.kt#TemplateNameAndDateDialog -> QhAlertDialog( | pages/Index.ets#Index.homeDestination -> onSaveTemplate: () => { -> this.saveTemplateProject =<br>pages/Index.ets#Index.mainShell -> if (this.saveTemplateProject !== undefined) { -> SaveTemplateDialog(<br>pages/ListTemplatesPage.ets#SaveTemplateDialog.build -> QhFormHost({ -> presentation: 'dialog' |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## time

- 呈现：`choiceDialog`
- Android：main/java/com/qinghui/tasks/QuickDateTimeSheet.kt、QhTimePickerDialog
- Harmony：components/QuickAddDateTimeSheet.ets、QhTimePickerDialog
- 入口/返回检查：source=初始确认目标或选择值；firstFrame=标题与可执行动作；applied=单次确认的结果；returned=取消或系统返回保持旧值

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `schedule.time` | 排期 → 选择时间 | `choiceDialog` | QuickDateTimeSheet.kt#QuickDateTimeSheet -> QhTimePickerDialog( | components/QuickAddDateTimeSheet.ets#QuickAddDateTimeSheet.build -> QhTimePickerDialog( |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## timeline

- 呈现：`inline`
- Android：main/java/com/qinghui/tasks/CalendarPage.kt、QhCalendarAgenda
- Harmony：components/CalendarWorkspace.ets、QhCalendarAgenda
- 入口/返回检查：source=父页面、选中项与滚动；held=可直接拖动时的中间位置；settled=更新后的内容和结果；returned=关闭或退出局部状态后恢复父页

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `calendar.blankSlot` | 日、三日和周时间轴 → 点击空档新建 | `taskDetail` | design/QhCalendarAgenda.kt#QhCalendarTimeline -> onAddSlot(dateText, "%02d:00".format(hour))<br>MainActivity.kt#QinghuiApp -> onAddSlot = editor::openAt<br>TaskEditorHost.kt#TaskEditorHost -> defaultDueTime = preset?.dueTime ?: request.time<br>QhTaskEditor.kt#QhTaskEditor -> QhTaskDetailSheet( | components/QhCalendarAgenda.ets#QhCalendarAgenda.dayGrid -> this.tapSlot(day.date, hour)<br>components/QhCalendarAgenda.ets#QhCalendarAgenda.tapSlot -> this.onAddSlot(date,<br>components/CalendarWorkspace.ets#CalendarWorkspace.agendaView -> onAddSlot: this.onAddSlot<br>pages/Index.ets#Index.calendarPage -> onAddSlot: (date: string, time: string) => { -> this.openCalendarSlotEditor(date, time);<br>pages/Index.ets#Index.openCalendarSlotEditor -> this.openEditorDraft(makeNewTask(<br>pages/TaskEditorPage.ets#TaskEditorPage.build -> QhTaskDetailSheet({ |
| `calendar.overlap` | 排期 → 时段重叠确认 | `choiceDialog` | CalendarScheduling.kt#CalendarSchedulingDialogs -> QhAlertDialog( | components/QhCalendarAgenda.ets#QhCalendarAgenda.build -> if (this.overlaps.length > 0) { -> QhFormHost({ -> presentation: 'dialog' |
| `calendar.slot` | 日周时间轴 → 选择排期时段 | `formDialog` | CalendarScheduling.kt#CalendarSchedulingDialogs -> state.pick?.let { -> CalendarSchedulePicker(<br>CalendarScheduling.kt#CalendarSchedulePicker -> QhAlertDialog( | components/QhCalendarAgenda.ets#QhCalendarAgenda.build -> CalendarPlanningSheet(<br>components/CalendarPlanningSheet.ets#CalendarPlanningSheet.build -> QhFormHost({ -> presentation: 'dialog' |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## today

- 呈现：`taskHome`
- Android：main/java/com/qinghui/tasks/MainActivity.kt、TaskPageContent
- Harmony：pages/Index.ets、TaskListView
- 入口/返回检查：source=从侧栏点实际范围；settled=选中项、标题、结果对应；returned=系统返回落点；restored=重开后所选范围

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| — | 尚未登记动作；先补 `design/parity/actions.json` | — | — | — |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## todaymenu

- 呈现：`menu`
- Android：main/java/com/qinghui/tasks/TaskPage.kt、TaskOverflowMenu
- Harmony：components/TaskPageHeader.ets、QhMenu
- 入口/返回检查：source=菜单对应记录与触发按钮；firstFrame=菜单的锚点与点按区域；selected=只作用于所选记录；returned=关闭后焦点和原选择

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| — | 尚未登记动作；先补 `design/parity/actions.json` | — | — | — |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## trash

- 呈现：`childPage`
- Android：main/java/com/qinghui/tasks/PlanningScreensHost.kt、RecentlyDeletedScreen
- Harmony：pages/Index.ets、RecentlyDeletedPage
- 入口/返回检查：source=实际父页与触发控件；firstFrame=新页的标题、正文和安全区；held=手势中页面位移；cancelled=撤回仍留在子页；returned=原来源、焦点与滚动恢复

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `trash.batchDelete` | 最近删除 → 多选 → 全选 → 批量删除 → 撤销 | `choiceDialog` | RecentlyDeletedScreen.kt#RecentlyDeletedScreen -> selection = selection.start()<br>RecentlyDeletedScreen.kt#RecentlyDeletedScreen -> selection = selection.toggleAll(availableIds)<br>RecentlyDeletedScreen.kt#RecentlyDeletedScreen -> deleteCandidates = selectedTasks<br>RecentlyDeletedScreen.kt#RecentlyDeletedScreen -> deleteCandidates.takeIf { it.isNotEmpty() }?.let { -> QhConfirmDialog(<br>design/QhManagementDialogs.kt#QhConfirmDialog -> QhAlertDialog( | pages/RecentlyDeletedPage.ets#RecentlyDeletedPage.startSelection -> this.selecting = true<br>pages/RecentlyDeletedPage.ets#RecentlyDeletedPage.toggleSelectAll -> TrashLifecycle.toggleAllSelected<br>pages/RecentlyDeletedPage.ets#RecentlyDeletedPage.build -> this.deleteTargets = this.selectedTasks()<br>pages/RecentlyDeletedPage.ets#RecentlyDeletedPage.build -> if (this.deleteTargets.length > 0) { -> QhConfirmDialog( |
| `trash.chooseDestination` | 最近删除 → 原清单失效 → 选择目标和返回 | `inline` | RecentlyDeletedScreen.kt#RecentlyDeletedScreen -> if (original == null || original.archived) choosing = task<br>RecentlyDeletedScreen.kt#RecentlyDeletedScreen -> choosing != null -> choosing = null | pages/RecentlyDeletedPage.ets#RecentlyDeletedPage.targetChanged -> this.navigation.addLayer(this.dismissTarget)<br>pages/RecentlyDeletedPage.ets#RecentlyDeletedPage.build -> if (this.deleteTargets.length > 0 || this.target !== undefined || this.selecting) { this.dismissTarget(); }<br>pages/RecentlyDeletedPage.ets#RecentlyDeletedPage.build -> this.targetPicker( |
| `trash.delete` | 最近删除 → 删除 → 确认 → 撤销 | `choiceDialog` | RecentlyDeletedScreen.kt#RecentlyDeletedScreen -> onClick = { deleteCandidates = listOf(task) }<br>RecentlyDeletedScreen.kt#RecentlyDeletedScreen -> deleteCandidates.takeIf { it.isNotEmpty() }?.let { -> QhConfirmDialog(<br>design/QhManagementDialogs.kt#QhConfirmDialog -> QhAlertDialog( | pages/RecentlyDeletedPage.ets#RecentlyDeletedPage.restoreLocation -> this.deleteTargets = [task]<br>pages/RecentlyDeletedPage.ets#RecentlyDeletedPage.build -> if (this.deleteTargets.length > 0) { -> QhConfirmDialog( |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## upcoming

- 呈现：`taskHome`
- Android：main/java/com/qinghui/tasks/MainActivity.kt、TaskPageContent
- Harmony：pages/Index.ets、TaskListView
- 入口/返回检查：source=从侧栏点实际范围；settled=选中项、标题、结果对应；returned=系统返回落点；restored=重开后所选范围

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| — | 尚未登记动作；先补 `design/parity/actions.json` | — | — | — |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## widget

- 呈现：`systemWidget`
- Android：main/AndroidManifest.xml、.TodayTasksWidgetProvider
- Harmony：../resources/base/profile/form_config.json、./ets/widgets/TodayTasksCard.ets
- 入口/返回检查：source=系统卡片入口与对象；settled=已到达对应任务或快速录入；returned=按平台返回约定结束

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| — | 尚未登记动作；先补 `design/parity/actions.json` | — | — | — |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## work

- 呈现：`taskHome`
- Android：main/java/com/qinghui/tasks/MainActivity.kt、TaskPageContent
- Harmony：pages/Index.ets、TaskListView
- 入口/返回检查：source=从侧栏点实际范围；settled=选中项、标题、结果对应；returned=系统返回落点；restored=重开后所选范围

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `task.batchDate` | 任务多选 → 批量改期 | `choiceDialog` | TaskOrganizationUi.kt#TaskOrganizationDialogs -> TaskOrganizationDialog.Date -> QhDatePickerDialog( | pages/Index.ets#Index.mainShell -> if (this.batchAction === TaskBatchAction.reschedule) { -> QhDatePickerDialog( |
| `task.batchMove` | 任务 → 批量移动至清单 | `choiceDialog` | TaskOrganizationUi.kt#TaskOrganizationDialogs -> TaskDestinationDialog(<br>TaskOrganizationUi.kt#TaskDestinationDialog -> QhAlertDialog( | pages/Index.ets#Index.mainShell -> if (this.batchAction === TaskBatchAction.move) { -> QhChoiceDialog(<br>components/QhChoiceDialog.ets#QhChoiceDialog.build -> QhFormHost({ -> presentation: 'dialog' |
| `task.batchSeries` | 批量修改 → 确认重复系列 | `choiceDialog` | TaskOrganizationUi.kt#TaskOrganizationDialogs -> is TaskOrganizationDialog.ConfirmSeries -> QhAlertDialog( | pages/Index.ets#Index.mainShell -> if (this.batchSeriesConfirmation !== undefined) { -> QhDialog( |
| `task.quickActions` | 长按任务 → 快捷操作 | `inputSheet` | MainActivity.kt#QinghuiApp -> TaskQuickActionsSheet(<br>TaskQuickActionsSheet.kt#TaskQuickActionsSheet -> QhBottomFormHost( | pages/Index.ets#Index.quickActions -> TaskQuickActionsSheet(<br>components/TaskQuickActionsSheet.ets#TaskQuickActionsSheet.build -> QhFormHost({ -> presentation: 'sheet' |
| `task.sort` | 任务 → 排序 | `choiceDialog` | MainActivity.kt#QinghuiApp -> TaskSortDialog(<br>TaskPageComponents.kt#TaskSortDialog -> QhAlertDialog( | pages/Index.ets#Index.mainShell -> if (this.taskSortSheetOpen) { -> QhChoiceDialog(<br>components/QhChoiceDialog.ets#QhChoiceDialog.build -> QhFormHost({ -> presentation: 'dialog' |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## year

- 呈现：`inline`
- Android：main/java/com/qinghui/tasks/CalendarPage.kt、QhCalendarYearView
- Harmony：components/CalendarWorkspace.ets、QhCalendarYearView
- 入口/返回检查：source=父页面、选中项与滚动；held=可直接拖动时的中间位置；settled=更新后的内容和结果；returned=关闭或退出局部状态后恢复父页

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| — | 尚未登记动作；先补 `design/parity/actions.json` | — | — | — |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条
