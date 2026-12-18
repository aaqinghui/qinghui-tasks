# 页面目录

> 由 `python3 tools/generate_page_catalog.py` 从 `design/parity/presentations.json`、
> `actions.json` 和 `interaction-journeys.json` 生成。不要手改；新增页面或动作先改注册表。
> 场景没有登记动作时，页面卡会明确写出“尚未登记”，这本身就是待补的契约。

当前覆盖 **47 个页面与场景**、**165 个动作**。

另有 **1 个场景已声明无可操作入口**：`controls`。

## 状态矩阵

每个页面在收口时按同一组数据核对：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条。

## about

- 呈现：`choiceDialog`
- Android：main/java/com/qinghui/tasks/SettingsShellHost.kt、AlertDialog
- Harmony：pages/Index.ets、QhDialog
- 入口/返回检查：source=初始确认目标或选择值；firstFrame=标题与可执行动作；applied=单次确认的结果；returned=取消或系统返回保持旧值

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `about.close` | 关于 → 知道了 | `choiceDialog` | SettingsShellHost.kt#SettingsShellHost -> QhAlertDialog( -> Text("知道了") | pages/Index.ets#Index.aboutNotice -> QhDialog({ -> confirmLabel: '知道了' |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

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
| `agenda.addTask` | 日程时间轴 → 空白时段添加任务 | `taskDetail` | CalendarPage.kt#CalendarPageContent -> QhCalendarAgenda( -> onAddSlot = onAddSlot<br>TaskEditorHost.kt#TaskEditorHost -> QhTaskEditor(<br>QhTaskEditor.kt#QhTaskEditor -> QhTaskDetailSheet( | components/CalendarWorkspace.ets#CalendarWorkspace.agendaView -> QhCalendarAgenda({ -> this.onAddSlot<br>pages/Index.ets#Index.calendarPage -> this.openCalendarSlotEditor(date, time)<br>pages/Index.ets#Index.taskDetail -> TaskEditorPage({<br>pages/TaskEditorPage.ets#TaskEditorPage.build -> QhTaskDetailSheet({ |
| `agenda.completeTask` | 日程列表 → 勾选完成 | `inline` | CalendarPage.kt#CalendarPageContent -> QhCalendarListView( -> onTaskToggle = onTaskToggle | components/CalendarWorkspace.ets#CalendarWorkspace.listView -> QhCalendarListView({ -> onToggleTask: (task: Task) => { |
| `agenda.openTask` | 日程列表 → 打开任务 | `taskDetail` | CalendarPage.kt#CalendarPageContent -> QhCalendarListView( -> onTaskEdit = onTaskEdit<br>TaskEditorHost.kt#TaskEditorHost -> QhTaskEditor(<br>QhTaskEditor.kt#QhTaskEditor -> QhTaskDetailSheet( | components/CalendarWorkspace.ets#CalendarWorkspace.listView -> QhCalendarListView({ -> onEditTask: (task: Task) => {<br>pages/Index.ets#Index.taskDetail -> TaskEditorPage({<br>pages/TaskEditorPage.ets#TaskEditorPage.build -> QhTaskDetailSheet({ |
| `agenda.quickActions` | 日程列表 → 长按快捷操作 | `inputSheet` | CalendarPage.kt#CalendarPageContent -> QhCalendarListView( -> onTaskQuickActions = onTaskQuickActions<br>QinghuiShellDialogs.kt#QinghuiQuickActionHost -> TaskQuickActionsSheet(<br>TaskQuickActionsSheet.kt#TaskQuickActionsSheet -> QhBottomFormHost( | components/CalendarWorkspace.ets#CalendarWorkspace.listView -> QhCalendarListView({ -> onQuickActions<br>pages/Index.ets#Index.calendarPage -> this.quickActionTask = task<br>components/TaskQuickActionsSheet.ets#TaskQuickActionsSheet.build -> QhFormHost({ -> presentation: 'sheet' |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## appearance

- 呈现：`childPage`
- Android：main/java/com/qinghui/tasks/SettingsShellHost.kt、AppearanceSettingsScreen
- Harmony：pages/Index.ets、AppearancePage
- 入口/返回检查：source=实际父页与触发控件；firstFrame=新页的标题、正文和安全区；held=手势中页面位移；cancelled=撤回仍留在子页；returned=原来源、焦点与滚动恢复

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `appearance.dynamicColor` | 外观 → 动态取色 | `inline` | appearance/AppearanceSettingsScreen.kt#AppearanceSettingsScreen -> DisplayChange(dynamicColor = it)<br>appearance/AppearanceSettingsScreen.kt#AppearanceSettingsScreen -> QhSettingsSurface { | pages/SettingsPlaceholderPage.ets#SettingsPlaceholderPage.appearanceCard -> this.onDynamicColorChange(enabled)<br>pages/SettingsPlaceholderPage.ets#SettingsPlaceholderPage.appearanceCard -> QhSettingsSurface({ |
| `appearance.palette` | 外观 → 品牌配色 | `inline` | appearance/AppearanceSettingsScreen.kt#AppearanceSettingsScreen -> DisplayChange(brand = it, dynamicColor = false)<br>appearance/AppearanceSettingsScreen.kt#AppearanceSettingsScreen -> QhSettingsSurface { | pages/SettingsPlaceholderPage.ets#SettingsPlaceholderPage.appearanceCard -> this.onThemePaletteChange(ThemePalette.values()[index])<br>pages/SettingsPlaceholderPage.ets#SettingsPlaceholderPage.appearanceCard -> QhSettingsSurface({ |
| `appearance.textSize` | 外观 → 字体大小 | `inline` | appearance/AppearanceSettingsScreen.kt#AppearanceSettingsScreen -> DisplayChange(textSize = it)<br>appearance/AppearanceSettingsScreen.kt#AppearanceSettingsScreen -> QhSettingsSurface { | pages/SettingsPlaceholderPage.ets#SettingsPlaceholderPage.appearanceCard -> this.onAppTextSizeChange(AppTextSize.values()[index])<br>pages/SettingsPlaceholderPage.ets#SettingsPlaceholderPage.appearanceCard -> QhSettingsSurface({ |
| `appearance.theme` | 外观 → 显示模式 | `inline` | appearance/AppearanceSettingsScreen.kt#AppearanceSettingsScreen -> values = ThemeMode.entries<br>appearance/AppearanceSettingsScreen.kt#AppearanceSettingsScreen -> QhSettingsSurface { | pages/SettingsPlaceholderPage.ets#SettingsPlaceholderPage.appearanceCard -> this.onThemeModeChange(values[index])<br>pages/SettingsPlaceholderPage.ets#SettingsPlaceholderPage.appearanceCard -> QhSettingsSurface({ |
| `settings.appearance.accent` | 外观 → 页面与控件 → 强调色 | `formDialog` | appearance/AppearanceSettingsScreen.kt#AccentEditor -> QhAlertDialog( | pages/AppearancePage.ets#AppearancePage.build -> this.accentEditor()<br>pages/AppearancePage.ets#AppearancePage.accentEditor -> QhFormHost({ -> presentation: 'dialog' |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## archive

- 呈现：`childPage`
- Android：main/java/com/qinghui/tasks/MainActivity.kt、CompletedTasksArchiveScreen
- Harmony：pages/Index.ets、CompletedArchivePage
- 入口/返回检查：source=实际父页与触发控件；firstFrame=新页的标题、正文和安全区；held=手势中页面位移；cancelled=撤回仍留在子页；returned=原来源、焦点与滚动恢复

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `archive.completeTask` | 已完成 → 取消完成并回到任务页 | `inline` | CompletedTasksArchiveScreen.kt#CompletedTasksArchiveScreen -> QhTaskRow( -> onToggle = { onToggle(task) } | pages/CompletedArchivePage.ets#CompletedArchivePage.build -> QhTaskRow({ -> this.onToggleTask(task) |
| `archive.openTask` | 已完成 → 轻触任务打开详情 | `taskDetail` | CompletedTasksArchiveScreen.kt#CompletedTasksArchiveScreen -> QhTaskRow( -> onEdit = { onEdit(task) }<br>TaskEditorHost.kt#TaskEditorHost -> QhTaskEditor(<br>QhTaskEditor.kt#QhTaskEditor -> QhTaskDetailSheet( | pages/CompletedArchivePage.ets#CompletedArchivePage.build -> QhTaskRow({ -> this.onOpenTask(task)<br>pages/Index.ets#Index.taskDetail -> TaskEditorPage({<br>pages/TaskEditorPage.ets#TaskEditorPage.build -> QhTaskDetailSheet({ |
| `task.archive.quickActions` | 已完成归档 → 长按快捷操作 | `inputSheet` | CompletedTasksArchiveScreen.kt#CompletedTasksArchiveScreen -> onQuickActions =<br>QinghuiShellDialogs.kt#QinghuiQuickActionHost -> TaskQuickActionsSheet(<br>TaskQuickActionsSheet.kt#TaskQuickActionsSheet -> QhBottomFormHost( | pages/CompletedArchivePage.ets#CompletedArchivePage.build -> onQuickActions:<br>pages/Index.ets#Index.quickActions -> TaskQuickActionsSheet(<br>components/TaskQuickActionsSheet.ets#TaskQuickActionsSheet.build -> QhFormHost({ -> presentation: 'sheet' |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## assistant

- 呈现：`mainTab`
- Android：main/java/com/qinghui/tasks/MainActivity.kt、AgentPage
- Harmony：pages/Index.ets、AgentPage
- 入口/返回检查：source=原分区和滚动位置；firstFrame=单一选中态、正文即时切换；restored=切回来源保留位置

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `agent.approval` | 助手写工具 → 审批面板 | `inputSheet` | AgentPage.kt#AgentPage -> if (pageActive && subPage == null) { -> AgentApprovalSheet(<br>AgentApprovalSheet.kt#AgentApprovalSheet -> QhBottomFormHost( | components/AgentPage.ets#AgentPage.openApprovalWindow -> this.approvalWindow.show(<br>components/QhDialogWindow.ets#QhDialogWindow.show -> openCustomDialog( |
| `agent.composer` | 助手会话 → 输入、发送或停止 | `inline` | AgentPage.kt#AgentPage -> AgentComposer(<br>AgentPageSections.kt#AgentComposer -> QhAgentComposerAction( | components/AgentPage.ets#AgentPage.chatPage -> this.composer()<br>components/AgentPage.ets#AgentPage.composer -> QhAgentComposerAction({ |
| `agent.history` | 助手 → 更多 → 会话历史 | `assistantPage` | AgentPage.kt#AgentPage -> if (subPage == AgentSubPage.History) { -> AgentHistoryPage(<br>AgentHistoryPage.kt#AgentHistoryPage -> QhAssistantPage { | components/AgentPage.ets#AgentPage.subPageHost -> this.historyPageHost()<br>components/AgentHistoryPage.ets#AgentHistoryPage.build -> QhAssistantPage({ |
| `agent.messageMenu` | 助手消息 → 长按复制或选择文本 | `inputSheet` | AgentPage.kt#AgentPage -> contextMessage?.let { -> QhContextMenu(<br>design/QhContextMenu.kt#QhContextMenu -> QhBottomFormHost( | components/AgentPage.ets#AgentPage.openContextMenu -> this.contextWindow.show(<br>components/QhDialogWindow.ets#QhDialogWindow.show -> openCustomDialog( |
| `agent.models` | 助手会话 → 模型菜单继承本页布局 | `menu` | AgentPage.kt#AgentPage -> QhAgentModelMenu( | components/AgentPage.ets#AgentPage.topBar -> QhAgentModelMenu({ |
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
| `caldisplay.monthStyle` | 视图与显示 → 简约／日程月历 | `menu` | design/QhCalendarOverflowMenu.kt#QhCalendarOverflowMenu -> QhMenu( -> QhMenuOption("${style.title}月历" | components/QhCalendarHeader.ets#QhCalendarPageHeader.displayItems -> label: '简约月历'<br>components/QhCalendarHeader.ets#QhCalendarPageHeader.moreButton -> QhMenu({ -> submenuItems: this.displayItems() |
| `caldisplay.views` | 视图与显示 → 日／三日／周／月视图 | `menu` | design/QhCalendarOverflowMenu.kt#QhCalendarOverflowMenu -> QhMenu( -> QhMenuOption("${mode.title}视图" | components/QhCalendarHeader.ets#QhCalendarPageHeader.displayItems -> label: `${CalendarViewMode.label(mode)}视图`<br>components/QhCalendarHeader.ets#QhCalendarPageHeader.moreButton -> QhMenu({ -> submenuItems: this.displayItems() |
| `caldisplay.weekGrid` | 视图与显示 → 周网格 | `menu` | design/QhCalendarOverflowMenu.kt#QhCalendarOverflowMenu -> QhMenu( -> QhMenuOption("周网格" | components/QhCalendarHeader.ets#QhCalendarPageHeader.displayItems -> label: '周网格'<br>components/QhCalendarHeader.ets#QhCalendarPageHeader.moreButton -> QhMenu({ -> submenuItems: this.displayItems() |
| `caldisplay.weekList` | 视图与显示 → 周列表 | `menu` | design/QhCalendarOverflowMenu.kt#QhCalendarOverflowMenu -> QhMenu( -> QhMenuOption("周列表" | components/QhCalendarHeader.ets#QhCalendarPageHeader.displayItems -> label: '周列表'<br>components/QhCalendarHeader.ets#QhCalendarPageHeader.moreButton -> QhMenu({ -> submenuItems: this.displayItems() |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## calendar

- 呈现：`inline`
- Android：main/java/com/qinghui/tasks/design/QhCalendarMonthPager.kt、QhCalendarMonthPage
- Harmony：components/CalendarMonthView.ets、QhCalendarMonthGrid
- 入口/返回检查：source=父页面、选中项与滚动；held=可直接拖动时的中间位置；settled=更新后的内容和结果；returned=关闭或退出局部状态后恢复父页

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `calendar.addTask` | 月历当天任务 → 添加任务 | `taskDetail` | design/QhCalendarMonthPager.kt#QhCalendarMonthPager -> QhCalendarSelectedDayTasks( -> onAdd = { onAddTask(date.toString(), "") }<br>TaskEditorHost.kt#TaskEditorHost -> QhTaskEditor(<br>QhTaskEditor.kt#QhTaskEditor -> QhTaskDetailSheet( | components/CalendarMonthView.ets#CalendarMonthView.monthPager -> QhCalendarMonthGrid({ -> this.onAddTask(date)<br>pages/Index.ets#Index.calendarPage -> this.openNewTaskEditor(date, time)<br>pages/Index.ets#Index.taskDetail -> TaskEditorPage({<br>pages/TaskEditorPage.ets#TaskEditorPage.build -> QhTaskDetailSheet({ |
| `calendar.completeTask` | 月历当天任务 → 勾选完成 | `inline` | design/QhCalendarMonthPager.kt#QhCalendarMonthPager -> QhCalendarSelectedDayTasks( -> onTaskToggle = onTaskToggle | components/CalendarMonthView.ets#CalendarMonthView.monthPager -> QhCalendarMonthGrid({ -> this.onToggleTask(task) |
| `calendar.next` | 日历 → 下一个时间段 | `inline` | design/QhCalendarPageHeader.kt#QhCalendarPageHeader -> onNext<br>MainActivity.kt#QinghuiApp -> QhCalendarPageHeader( | components/QhCalendarHeader.ets#QhCalendarPageHeader.normalHeader -> this.onNext()<br>pages/Index.ets#Index.homeDestination -> QhCalendarPageHeader({ |
| `calendar.openTask` | 月历当天任务 → 打开详情 | `taskDetail` | design/QhCalendarMonthPager.kt#QhCalendarMonthPager -> QhCalendarSelectedDayTasks( -> onTaskEdit = onTaskEdit<br>TaskEditorHost.kt#TaskEditorHost -> QhTaskEditor(<br>QhTaskEditor.kt#QhTaskEditor -> QhTaskDetailSheet( | components/CalendarMonthView.ets#CalendarMonthView.monthPager -> QhCalendarMonthGrid({ -> this.onEditTask(task)<br>pages/Index.ets#Index.taskDetail -> TaskEditorPage({<br>pages/TaskEditorPage.ets#TaskEditorPage.build -> QhTaskDetailSheet({ |
| `calendar.previous` | 日历 → 上一个时间段 | `inline` | design/QhCalendarPageHeader.kt#QhCalendarPageHeader -> onPrevious<br>MainActivity.kt#QinghuiApp -> QhCalendarPageHeader( | components/QhCalendarHeader.ets#QhCalendarPageHeader.normalHeader -> this.onPrevious()<br>pages/Index.ets#Index.homeDestination -> QhCalendarPageHeader({ |
| `calendar.quickActions` | 月历当天任务 → 长按快捷操作 | `inputSheet` | design/QhCalendarMonthPager.kt#QhCalendarMonthPager -> QhCalendarSelectedDayTasks( -> onTaskQuickActions = onTaskQuickActions<br>QinghuiShellDialogs.kt#QinghuiQuickActionHost -> TaskQuickActionsSheet(<br>TaskQuickActionsSheet.kt#TaskQuickActionsSheet -> QhBottomFormHost( | components/CalendarMonthView.ets#CalendarMonthView.monthPager -> QhCalendarMonthGrid({ -> this.onQuickActions<br>pages/Index.ets#Index.calendarPage -> this.quickActionTask = task<br>components/TaskQuickActionsSheet.ets#TaskQuickActionsSheet.build -> QhFormHost({ -> presentation: 'sheet' |
| `calendar.selectDate` | 月历 → 轻触日期展开当天任务 | `inline` | design/QhCalendarMonthGrid.kt#QhCalendarDayCell -> onClick = { onSelect(date.toString()) }<br>design/QhCalendarMonthGrid.kt#QhCalendarWeekRow -> QhCalendarDayCell( | components/QhCalendarMonthGrid.ets#QhCalendarMonthGrid.monthCell -> this.onSelectDate(cell.date)<br>components/CalendarMonthView.ets#CalendarMonthView.monthPager -> QhCalendarMonthGrid({ -> onSelectDate: |
| `calendar.today` | 日历 → 回到今天 | `menu` | design/QhCalendarOverflowMenu.kt#QhCalendarOverflowMenu -> QhMenu( -> QhMenuOption("回到今天" | components/QhCalendarHeader.ets#QhCalendarPageHeader.menuItems -> this.onToday()<br>components/QhCalendarHeader.ets#QhCalendarPageHeader.moreButton -> QhMenu({ -> items: this.menuItems() |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## calmenu

- 呈现：`menu`
- Android：main/java/com/qinghui/tasks/design/QhCalendarPageHeader.kt、QhCalendarOverflowMenu
- Harmony：components/QhCalendarHeader.ets、QhMenu
- 入口/返回检查：source=菜单对应记录与触发按钮；firstFrame=菜单的锚点与点按区域；selected=只作用于所选记录；returned=关闭后焦点和原选择

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `calmenu.display` | 日历更多操作 → 视图与显示 | `menu` | design/QhCalendarOverflowMenu.kt#QhCalendarOverflowMenu -> QhMenu( -> label = "视图与显示" | components/QhCalendarHeader.ets#QhCalendarPageHeader.menuItems -> label: '视图与显示'<br>components/QhCalendarHeader.ets#QhCalendarPageHeader.moreButton -> QhMenu({ -> items: this.menuItems() |
| `calmenu.filter` | 日历更多操作 → 筛选 | `menu` | design/QhCalendarOverflowMenu.kt#QhCalendarOverflowMenu -> QhMenu( -> label = "筛选" | components/QhCalendarHeader.ets#QhCalendarPageHeader.menuItems -> label: '筛选'<br>components/QhCalendarHeader.ets#QhCalendarPageHeader.moreButton -> QhMenu({ -> items: this.menuItems() |
| `calmenu.pickDate` | 日历更多操作 → 选择日期 | `menu` | design/QhCalendarOverflowMenu.kt#QhCalendarOverflowMenu -> QhMenu( -> QhMenuOption("选择日期" | components/QhCalendarHeader.ets#QhCalendarPageHeader.menuItems -> label: '选择日期'<br>components/QhCalendarHeader.ets#QhCalendarPageHeader.moreButton -> QhMenu({ -> items: this.menuItems() |
| `calmenu.search` | 日历更多操作 → 搜索任务 | `menu` | design/QhCalendarOverflowMenu.kt#QhCalendarOverflowMenu -> QhMenu( -> label = if (searchOpen) "关闭搜索" else "搜索任务" | components/QhCalendarHeader.ets#QhCalendarPageHeader.menuItems -> label: '搜索任务'<br>components/QhCalendarHeader.ets#QhCalendarPageHeader.moreButton -> QhMenu({ -> items: this.menuItems() |
| `calmenu.today` | 日历更多操作 → 回到今天 | `menu` | design/QhCalendarOverflowMenu.kt#QhCalendarOverflowMenu -> QhMenu( -> QhMenuOption("回到今天" | components/QhCalendarHeader.ets#QhCalendarPageHeader.menuItems -> label: '回到今天'<br>components/QhCalendarHeader.ets#QhCalendarPageHeader.moreButton -> QhMenu({ -> items: this.menuItems() |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## confirm

- 呈现：`choiceDialog`
- Android：main/java/com/qinghui/tasks/QhTaskEditor.kt、AlertDialog
- Harmony：pages/TaskEditorPage.ets、QhDialog
- 入口/返回检查：source=初始确认目标或选择值；firstFrame=标题与可执行动作；applied=单次确认的结果；returned=取消或系统返回保持旧值

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `task.delete.confirm` | 任务编辑 → 删除任务／跳过本次 → 确认 | `choiceDialog` | QhTaskEditor.kt#QhTaskEditor -> onDelete = { showDeleteConfirmation = true }<br>QhTaskEditor.kt#QhTaskEditor -> if (showDeleteConfirmation && initialTask != null) { -> QhAlertDialog( | pages/TaskEditorPage.ets#TaskEditorPage.dialogs -> if (this.showDeleteDialog) { -> QhDialog({ |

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
| — | 已声明无可操作入口 | — | — | — |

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
| `drawer.all` | 侧栏 → 所有任务 | `drawer` | design/QhDrawer.kt#QhDrawer -> onNavigate(TaskTab.Lists)<br>MainActivity.kt#QinghuiApp -> DrawerNavigationHost(<br>QinghuiDrawerSheet.kt#QinghuiDrawerSheet -> QhDrawer( | components/TaskDrawer.ets#TaskDrawer.allShortcut -> this.onSelectView(TaskView.allView())<br>pages/Index.ets#Index.drawerPanel -> TaskDrawer({ |
| `drawer.category` | 侧栏 → 分类快捷入口 | `drawer` | design/QhDrawer.kt#QhDrawer -> onSelectCategory(category.id)<br>MainActivity.kt#QinghuiApp -> DrawerNavigationHost(<br>QinghuiDrawerSheet.kt#QinghuiDrawerSheet -> QhDrawer( | components/TaskDrawer.ets#TaskDrawer.categoryShortcut -> this.onSelectCategory(category.id)<br>pages/Index.ets#Index.drawerPanel -> TaskDrawer({ |
| `drawer.completed` | 侧栏 → 已完成 | `drawer` | design/QhDrawer.kt#QhDrawer -> onClick = onShowCompleted<br>MainActivity.kt#QinghuiApp -> DrawerNavigationHost(<br>QinghuiDrawerSheet.kt#QinghuiDrawerSheet -> QhDrawer( | components/TaskDrawer.ets#TaskDrawer.utilityViews -> onTap: this.onShowCompleted<br>pages/Index.ets#Index.drawerPanel -> TaskDrawer({ |
| `drawer.filter` | 侧栏 → 我的筛选器 | `drawer` | design/QhDrawer.kt#QhDrawer -> onSelectFilter(filter)<br>MainActivity.kt#QinghuiApp -> DrawerNavigationHost(<br>QinghuiDrawerSheet.kt#QinghuiDrawerSheet -> QhDrawer( | components/TaskDrawer.ets#TaskDrawer.savedFilterItem -> this.onApplySaved(filter)<br>pages/Index.ets#Index.drawerPanel -> TaskDrawer({ |
| `drawer.management` | 侧栏 → 管理 | `drawer` | design/QhDrawer.kt#QhDrawer -> onClick = onManage<br>MainActivity.kt#QinghuiApp -> DrawerNavigationHost(<br>QinghuiDrawerSheet.kt#QinghuiDrawerSheet -> QhDrawer( | components/TaskDrawer.ets#TaskDrawer.utilityViews -> onTap: this.onOpenManagement<br>pages/Index.ets#Index.drawerPanel -> TaskDrawer({ |
| `drawer.open` | 任务页／日历／矩阵页头 → 打开侧栏 | `drawer` | TaskPage.kt#TaskPageHeader -> onOpenDrawer<br>MatrixPage.kt#MatrixPageHeader -> onOpenDrawer<br>design/QhCalendarPageHeader.kt#QhCalendarPageHeader -> onOpenDrawer<br>MainActivity.kt#QinghuiApp -> DrawerNavigationHost(<br>QinghuiDrawerSheet.kt#QinghuiDrawerSheet -> QhDrawer( | components/TaskPageHeader.ets#TaskPageHeader.normalHeader -> this.onMenu()<br>components/QhCalendarHeader.ets#QhCalendarPageHeader.normalHeader -> this.onMenu()<br>pages/Index.ets#Index.homeDestination -> } else if (this.activeSection === MainSection.matrix) { -> this.drawerOpen = true<br>pages/Index.ets#Index.drawerPanel -> TaskDrawer({ |
| `drawer.project` | 侧栏 → 我的清单 | `drawer` | design/QhDrawer.kt#QhDrawer -> onSelectProject(project.id)<br>MainActivity.kt#QinghuiApp -> DrawerNavigationHost(<br>QinghuiDrawerSheet.kt#QinghuiDrawerSheet -> QhDrawer( | components/TaskDrawer.ets#TaskDrawer.projectItem -> this.onSelectView(TaskView.projectView(project.id, project.name))<br>pages/Index.ets#Index.drawerPanel -> TaskDrawer({ |
| `drawer.search` | 侧栏 → 搜索任务 | `drawer` | design/QhDrawer.kt#QhDrawer -> onClick = onSearch<br>MainActivity.kt#QinghuiApp -> DrawerNavigationHost(<br>QinghuiDrawerSheet.kt#QinghuiDrawerSheet -> QhDrawer( | components/TaskDrawer.ets#TaskDrawer.build -> this.onOpenSearch()<br>pages/Index.ets#Index.drawerPanel -> TaskDrawer({ |
| `drawer.settings` | 侧栏 → 设置 | `drawer` | design/QhDrawer.kt#QhDrawer -> onClick = onSettings<br>MainActivity.kt#QinghuiApp -> DrawerNavigationHost(<br>QinghuiDrawerSheet.kt#QinghuiDrawerSheet -> QhDrawer( | components/TaskDrawer.ets#TaskDrawer.utilityViews -> onTap: this.onOpenSettings<br>pages/Index.ets#Index.drawerPanel -> TaskDrawer({ |
| `drawer.systemViews` | 侧栏 → 收集箱、今天、未来 7 天 | `drawer` | design/QhDrawer.kt#QhDrawer -> onClick = { if (tab == TaskTab.Inbox) onSelectProject("inbox") else onNavigate(tab) }<br>MainActivity.kt#QinghuiApp -> DrawerNavigationHost(<br>QinghuiDrawerSheet.kt#QinghuiDrawerSheet -> QhDrawer( | components/TaskDrawer.ets#TaskDrawer.taskViews -> this.onSelectView(TaskView.todayView())<br>pages/Index.ets#Index.drawerPanel -> TaskDrawer({ |
| `drawer.trash` | 侧栏 → 最近删除 | `drawer` | design/QhDrawer.kt#QhDrawer -> onClick = onShowRecentlyDeleted<br>MainActivity.kt#QinghuiApp -> DrawerNavigationHost(<br>QinghuiDrawerSheet.kt#QinghuiDrawerSheet -> QhDrawer( | components/TaskDrawer.ets#TaskDrawer.utilityViews -> onTap: this.onOpenRecentlyDeleted<br>pages/Index.ets#Index.drawerPanel -> TaskDrawer({ |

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

## externalEvent

- 呈现：`readDialog`
- Android：main/java/com/qinghui/tasks/ExternalCalendarPageHost.kt、ExternalEventDetailDialog
- Harmony：pages/Index.ets、QhExternalEventDialog
- 入口/返回检查：source=从两个真实入口打开同一对象；firstFrame=来源及完整正文；settled=长正文可读到末尾；returned=关闭回原查询、列表或日期

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `external.read` | 日历与搜索 → 只读订阅日程全文 | `readDialog` | ExternalCalendarPageHost.kt#ExternalCalendarEventHost -> ExternalEventDetailDialog(<br>ExternalCalendarScreen.kt#ExternalEventDetailDialog -> QhAlertDialog( | pages/Index.ets#Index.calendarPage -> onOpenExternalEvent: (event: ExternalCalendarEvent) => { -> this.externalDetail = event<br>pages/Index.ets#Index.inlineSearch -> onOpenExternal: (event: ExternalCalendarEvent) => { -> this.externalDetail = event<br>pages/Index.ets#Index.mainShell -> QhExternalEventDialog(<br>components/QhExternalCalendar.ets#QhExternalEventDialog.build -> QhContentDialog( |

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
| `task.inbox.complete` | 收集箱 → 勾选任务完成或撤销 | `inline` | TaskPage.kt#TaskPageRow -> QhTaskRow( -> onToggle = { | pages/Index.ets#Index.taskListContent -> TaskListView({ -> onToggleTask: (task: Task) => { |
| `task.inbox.filter` | 收集箱 → 筛选条 | `inputSheet` | TaskPage.kt#TaskPageHeader -> TaskFilterRail( -> onOpenFilter = onOpenFilter<br>MainActivity.kt#QinghuiApp -> TaskFilterSheet(<br>TaskFilterUi.kt#TaskFilterSheet -> QhBottomFormHost( | components/TaskPageHeader.ets#TaskPageHeader.normalHeader -> TaskFilterBar({ -> onOpen: () => {<br>pages/Index.ets#Index.mainShell -> TaskFilterSheet(<br>components/TaskFilterSheet.ets#TaskFilterSheet.build -> QhFormHost({ -> presentation: 'sheet' |
| `task.inbox.menu` | 收集箱 → 页头更多操作 | `menu` | TaskPage.kt#TaskPageHeader -> TaskOverflowMenu(<br>TaskPage.kt#TaskOverflowMenu -> QhMenu( | components/TaskPageHeader.ets#TaskPageHeader.normalHeader -> QhMenu({ |
| `task.inbox.open` | 收集箱 → 轻触任务行打开详情 | `taskDetail` | TaskPage.kt#TaskPageRow -> actions.onEdit(task)<br>TaskEditorHost.kt#TaskEditorHost -> QhTaskEditor(<br>QhTaskEditor.kt#QhTaskEditor -> QhTaskDetailSheet( | pages/Index.ets#Index.taskListContent -> onEditTask: (task: Task) => { -> this.openEditor(task)<br>pages/Index.ets#Index.taskDetail -> TaskEditorPage({<br>pages/TaskEditorPage.ets#TaskEditorPage.build -> QhTaskDetailSheet({ |
| `task.inbox.search` | 收集箱 → 页头搜索当前范围或全部清单 | `inlineSearch` | TaskPage.kt#TaskPageHeader -> if (searchOpen) { -> SearchInputAndScope( | pages/Index.ets#Index.homeDestination -> TaskPageHeader({ -> onSearch: () => {<br>pages/Index.ets#Index.inlineSearch -> QhInlineSearchBar({ |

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
| `matrix.addTask` | 矩阵 → 右下角 + 新建任务 | `taskDetail` | MainActivity.kt#QinghuiApp -> QhFloatingActionButton( -> editor.openAt(newTaskDefaultDate, "")<br>TaskEditorHost.kt#TaskEditorHost -> QhTaskEditor(<br>QhTaskEditor.kt#QhTaskEditor -> QhTaskDetailSheet( | components/MatrixView.ets#MatrixView.build -> QhFloatingActionButton({ -> this.onAddTask()<br>pages/Index.ets#Index.matrixPage -> this.openNewTaskEditor(todayIso())<br>pages/Index.ets#Index.taskDetail -> TaskEditorPage({<br>pages/TaskEditorPage.ets#TaskEditorPage.build -> QhTaskDetailSheet({ |
| `matrix.filter` | 矩阵 → 筛选 | `inputSheet` | MatrixPage.kt#MatrixPageHeader -> onOpenFilter<br>MainActivity.kt#QinghuiApp -> CalendarFilterSheet(<br>CalendarFilterSheet.kt#CalendarFilterSheet -> QhBottomFormHost( | pages/Index.ets#Index.matrixFilterButton -> this.openContextFilter(MainSection.matrix)<br>pages/Index.ets#Index.mainShell -> if (this.contextFilterOpen) { -> ContextFilterSheet(<br>components/ContextFilterSheet.ets#ContextFilterSheet.build -> QhFormHost({ -> presentation: 'sheet' |
| `matrix.openTask` | 矩阵 → 轻触卡片打开详情 | `taskDetail` | MatrixBoard.kt#MatrixBoard -> QhMatrixTaskCard( -> onTaskClick<br>TaskEditorHost.kt#TaskEditorHost -> QhTaskEditor(<br>QhTaskEditor.kt#QhTaskEditor -> QhTaskDetailSheet( | components/MatrixView.ets#MatrixView.quadrant -> MatrixQuadrantView({ -> onEditTask: (task: Task) => {<br>pages/Index.ets#Index.taskDetail -> TaskEditorPage({<br>pages/TaskEditorPage.ets#TaskEditorPage.build -> QhTaskDetailSheet({ |
| `matrix.search` | 矩阵 → 页头搜索 | `inlineSearch` | MatrixPage.kt#MatrixPageHeader -> onToggleSearch<br>MainActivity.kt#QinghuiApp -> SearchInputAndScope( | pages/Index.ets#Index.homeDestination -> } else if (this.activeSection === MainSection.matrix) { -> this.openTaskSearch()<br>pages/Index.ets#Index.inlineSearch -> QhInlineSearchBar({ |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## menu

- 呈现：`menu`
- Android：main/java/com/qinghui/tasks/TaskPage.kt、TaskOverflowMenu
- Harmony：components/TaskPageHeader.ets、QhMenu
- 入口/返回检查：source=菜单对应记录与触发按钮；firstFrame=菜单的锚点与点按区域；selected=只作用于所选记录；returned=关闭后焦点和原选择

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `menu.filter` | 清单更多操作 → 筛选／编辑筛选器 | `menu` | TaskPage.kt#TaskOverflowMenu -> QhMenu( -> QhMenuOption(if (namedFilter) "编辑筛选器" else "筛选" | components/TaskPageHeader.ets#TaskPageHeader.menuItems -> label: this.namedFilter ? '编辑筛选器' : '筛选'<br>components/TaskPageHeader.ets#TaskPageHeader.normalHeader -> QhMenu({ -> items: this.menuItems() |
| `menu.multiSelect` | 清单更多操作 → 多选任务 | `menu` | TaskPage.kt#TaskOverflowMenu -> QhMenu( -> label = "多选任务" | components/TaskPageHeader.ets#TaskPageHeader.menuItems -> label: '多选任务'<br>components/TaskPageHeader.ets#TaskPageHeader.normalHeader -> QhMenu({ -> items: this.menuItems() |
| `menu.saveTemplate` | 清单更多操作 → 保存为模板 | `menu` | TaskPage.kt#TaskOverflowMenu -> QhMenu( -> QhMenuOption("保存为模板" | components/TaskPageHeader.ets#TaskPageHeader.menuItems -> label: '保存为模板'<br>components/TaskPageHeader.ets#TaskPageHeader.normalHeader -> QhMenu({ -> items: this.menuItems() |
| `menu.sort` | 清单更多操作 → 排序方式 | `menu` | TaskPage.kt#TaskOverflowMenu -> QhMenu( -> label = "排序方式" | components/TaskPageHeader.ets#TaskPageHeader.menuItems -> label: '排序方式'<br>components/TaskPageHeader.ets#TaskPageHeader.normalHeader -> QhMenu({ -> items: this.menuItems() |
| `menu.templates` | 清单更多操作 → 清单模板 | `menu` | TaskPage.kt#TaskOverflowMenu -> QhMenu( -> QhMenuOption("清单模板" | components/TaskPageHeader.ets#TaskPageHeader.menuItems -> label: '清单模板'<br>components/TaskPageHeader.ets#TaskPageHeader.normalHeader -> QhMenu({ -> items: this.menuItems() |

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
| `search.scope` | 搜索框 → 当前范围／全部清单 | `inlineSearch` | GlobalTaskSearch.kt#SearchScopeControl -> label = "全部清单"<br>GlobalTaskSearch.kt#SearchInputAndScope -> SearchScopeControl( | components/QhInlineSearchBar.ets#QhInlineSearchBar.scopePicker -> label: '全部清单'<br>pages/Index.ets#Index.inlineSearch -> QhInlineSearchBar({ |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## settings

- 呈现：`childPage`
- Android：main/java/com/qinghui/tasks/MainActivity.kt、SettingsHome
- Harmony：pages/Index.ets、QhSettingsHome
- 入口/返回检查：source=实际父页与触发控件；firstFrame=新页的标题、正文和安全区；held=手势中页面位移；cancelled=撤回仍留在子页；returned=原来源、焦点与滚动恢复

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `settings.openAbout` | 设置 → 关于 | `choiceDialog` | SettingsHome.kt#SettingsShortcutGrid -> onOpen(destination)<br>SettingsShellHost.kt#SettingsShellHost -> if (navigation.current == SettingsDestination.About) { -> QhAlertDialog( | components/QhSettingsHome.ets#QhSettingsHome.group -> this.onOpen(item.route)<br>pages/Index.ets#Index.settingsHome -> if (route === 'about') { -> this.showAbout(profile)<br>pages/Index.ets#Index.aboutNotice -> QhDialog({ |
| `settings.openAccount` | 设置 → 账号与服务器 | `formDialog` | SettingsHome.kt#SettingsHome -> onOpen(SettingsDestination.HttpServer)<br>SettingsShellHost.kt#SettingsShellHost -> if (navigation.httpServerVisible) { -> QhSyncServerSettings(<br>design/QhSyncSettings.kt#QhSyncServerSettings -> QhAlertDialog( | components/QhSettingsHome.ets#QhSettingsHome.build -> this.onOpen('account')<br>pages/Index.ets#Index.settingsHome -> if (route === 'sync' || route === 'account') { -> this.settingsForm = route<br>pages/Index.ets#Index.build -> if (this.settingsForm.length > 0) { -> SyncSettingsPage(<br>pages/SyncSettingsPage.ets#SyncSettingsPage.build -> if (this.section === 'account') { -> QhFormHost({ presentation: 'dialog' |
| `settings.openAppearance` | 设置 → 外观 | `childPage` | SettingsHome.kt#SettingsShortcutGrid -> onOpen(destination)<br>SettingsShellHost.kt#SettingsShellHost -> QhChildPageHost( | components/QhSettingsHome.ets#QhSettingsHome.group -> this.onOpen(item.route)<br>pages/Index.ets#Index.settingsHome -> onOpen: (route: string) => { -> this.pathStack.pushPathByName(route<br>pages/Index.ets#Index.pageMap -> NavDestination() |
| `settings.openCalendarDisplay` | 设置 → 日历显示 | `childPage` | SettingsHome.kt#SettingsShortcutGrid -> onOpen(destination)<br>SettingsShellHost.kt#SettingsShellHost -> QhChildPageHost( | components/QhSettingsHome.ets#QhSettingsHome.group -> this.onOpen(item.route)<br>pages/Index.ets#Index.settingsHome -> onOpen: (route: string) => { -> this.pathStack.pushPathByName(route<br>pages/Index.ets#Index.pageMap -> NavDestination() |
| `settings.openCompletedOptions` | 设置 → 已完成选项 | `childPage` | SettingsHome.kt#SettingsShortcutGrid -> onOpen(destination)<br>SettingsShellHost.kt#SettingsShellHost -> QhChildPageHost( | components/QhSettingsHome.ets#QhSettingsHome.group -> this.onOpen(item.route)<br>pages/Index.ets#Index.settingsHome -> onOpen: (route: string) => { -> this.pathStack.pushPathByName(route<br>pages/Index.ets#Index.pageMap -> NavDestination() |
| `settings.openExternal` | 设置 → 外部日历 | `childPage` | SettingsHome.kt#SettingsShortcutGrid -> onOpen(destination)<br>SettingsShellHost.kt#SettingsShellHost -> QhChildPageHost( | components/QhSettingsHome.ets#QhSettingsHome.group -> this.onOpen(item.route)<br>pages/Index.ets#Index.settingsHome -> onOpen: (route: string) => { -> this.pathStack.pushPathByName(route<br>pages/Index.ets#Index.pageMap -> NavDestination() |
| `settings.openMainTabs` | 设置 → 底栏页面 | `childPage` | SettingsHome.kt#SettingsShortcutGrid -> onOpen(destination)<br>SettingsShellHost.kt#SettingsShellHost -> QhChildPageHost( | components/QhSettingsHome.ets#QhSettingsHome.group -> this.onOpen(item.route)<br>pages/Index.ets#Index.settingsHome -> onOpen: (route: string) => { -> this.pathStack.pushPathByName(route<br>pages/Index.ets#Index.pageMap -> NavDestination() |
| `settings.openRecentlyDeletedOptions` | 设置 → 最近删除选项 | `childPage` | SettingsHome.kt#SettingsShortcutGrid -> onOpen(destination)<br>SettingsShellHost.kt#SettingsShellHost -> QhChildPageHost( | components/QhSettingsHome.ets#QhSettingsHome.group -> this.onOpen(item.route)<br>pages/Index.ets#Index.settingsHome -> onOpen: (route: string) => { -> this.pathStack.pushPathByName(route<br>pages/Index.ets#Index.pageMap -> NavDestination() |
| `settings.openSync` | 设置 → 同步与备份 | `formDialog` | SettingsHome.kt#SettingsShortcutGrid -> onOpen(destination)<br>SettingsShellHost.kt#SettingsShellHost -> if (navigation.syncPanelVisible) { -> QhSyncSettings(<br>design/QhSyncSettings.kt#QhSyncSettings -> QhAlertDialog( | components/QhSettingsHome.ets#QhSettingsHome.group -> this.onOpen(item.route)<br>pages/Index.ets#Index.settingsHome -> if (route === 'sync' || route === 'account') { -> this.settingsForm = route<br>pages/Index.ets#Index.build -> if (this.settingsForm.length > 0) { -> SyncSettingsPage(<br>pages/SyncSettingsPage.ets#SyncSettingsPage.build -> if (this.section === 'sync') { -> QhFormHost({ presentation: 'dialog' |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## settingsOptions

- 呈现：`childPage`
- Android：main/java/com/qinghui/tasks/SettingsShellHost.kt、SettingsOptionsScreen
- Harmony：pages/Index.ets、SettingsPlaceholderPage
- 入口/返回检查：source=实际父页与触发控件；firstFrame=新页的标题、正文和安全区；held=手势中页面位移；cancelled=撤回仍留在子页；returned=原来源、焦点与滚动恢复

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `settingsOptions.calendarDisplay` | 日历显示 → 农历、节假日、纪念日、每日上限、标题字数 | `inline` | AppSettingsScreen.kt#SettingsOptionsScreen -> SettingsDestination.CalendarDisplay -> { -> onCheckedChange = onCalendarShowLunarChanged<br>AppSettingsScreen.kt#SettingsOptionsScreen -> QhSettingsSurface { | pages/SettingsPlaceholderPage.ets#SettingsPlaceholderPage.calendarCard -> '农历与节气'<br>pages/SettingsPlaceholderPage.ets#SettingsPlaceholderPage.calendarCard -> QhSettingsSurface({ |
| `settingsOptions.completed` | 已完成选项 → 显示策略与查看入口 | `inline` | AppSettingsScreen.kt#SettingsOptionsScreen -> SettingsDestination.CompletedOptions -> { -> onCompletedModeChanged(<br>AppSettingsScreen.kt#SettingsOptionsScreen -> QhSettingsSurface { | pages/SettingsPlaceholderPage.ets#SettingsPlaceholderPage.completedCard -> this.onCompletedModeChange(mode)<br>pages/SettingsPlaceholderPage.ets#SettingsPlaceholderPage.completedCard -> QhSettingsSurface({ |
| `settingsOptions.mainTabs` | 底栏页面 → 排序、隐藏、添加 | `inline` | AppSettingsScreen.kt#SettingsOptionsScreen -> SettingsDestination.MainTabs -> { -> onMainTabsChanged(<br>AppSettingsScreen.kt#SettingsOptionsScreen -> QhSettingsSurface { | pages/SettingsPlaceholderPage.ets#SettingsPlaceholderPage.mainNavigationCard -> this.moveSection(index, -1)<br>pages/SettingsPlaceholderPage.ets#SettingsPlaceholderPage.mainNavigationCard -> QhSettingsSurface({ |
| `settingsOptions.recentlyDeleted` | 最近删除选项 → 保留天数 | `inline` | AppSettingsScreen.kt#SettingsOptionsScreen -> SettingsDestination.RecentlyDeletedOptions -> { -> onSelect = onTrashRetentionChanged<br>AppSettingsScreen.kt#SettingsOptionsScreen -> QhSettingsSurface { | pages/SettingsPlaceholderPage.ets#SettingsPlaceholderPage.trashCard -> this.onTrashRetentionChange(days)<br>pages/SettingsPlaceholderPage.ets#SettingsPlaceholderPage.trashCard -> QhSettingsSurface({ |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## shell

- 呈现：`mainTab`
- Android：main/java/com/qinghui/tasks/MainActivity.kt、RetainedPageHost
- Harmony：pages/Index.ets、Navigation
- 入口/返回检查：source=原分区和滚动位置；firstFrame=单一选中态、正文即时切换；restored=切回来源保留位置

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `shell.bottomBar` | 底栏 → 切换任务、矩阵、日历、我的、助手 | `mainTab` | MainActivity.kt#QinghuiApp -> QhBottomBar( -> onSelect = { section -> | pages/Index.ets#Index.homeDestination -> QhBottomBar({ -> onSelect: (section: string) => |
| `shell.fab` | 右下角 + → 新建任务 | `taskDetail` | MainActivity.kt#QinghuiApp -> QhFloatingActionButton( -> onClick = { -> editor.openAt(newTaskDefaultDate, "")<br>TaskEditorHost.kt#TaskEditorHost -> QhTaskEditor(<br>QhTaskEditor.kt#QhTaskEditor -> QhTaskDetailSheet( | pages/Index.ets#Index.taskListContent -> QhFloatingActionButton({ -> onTap: () => { -> this.openNewTaskEditor(this.selectedView.type === TaskView.upcoming ? addDaysIso(today, 1) : today)<br>pages/Index.ets#Index.taskDetail -> TaskEditorPage({<br>pages/TaskEditorPage.ets#TaskEditorPage.build -> QhTaskDetailSheet({ |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## subscriptionCreate

- 呈现：`formDialog`
- Android：main/java/com/qinghui/tasks/ExternalCalendarScreen.kt、AddExternalCalendarDialog
- Harmony：pages/ExternalCalendarPage.ets、ExternalCalendarCreateDialog
- 入口/返回检查：source=触发动作和已有值；firstFrame=正文与动作区一次出现；waiting=慢响应或保存中所见；applied=同一次提交只执行一次；returned=取消或返回原入口

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `external.create` | 订阅 → 添加外部日历 | `formDialog` | ExternalCalendarScreen.kt#ExternalCalendarScreen -> onClick = { showAdd = true }<br>ExternalCalendarScreen.kt#ExternalCalendarScreen -> if (showAdd) { -> AddExternalCalendarDialog(<br>ExternalCalendarScreen.kt#AddExternalCalendarDialog -> QhAlertDialog( | pages/ExternalCalendarPage.ets#ExternalCalendarPage.build -> onTap: () => { this.openCreate(); }<br>pages/ExternalCalendarPage.ets#ExternalCalendarPage.build -> if (this.editorOpen) { -> ExternalCalendarCreateDialog(<br>components/ExternalCalendarCreateDialog.ets#ExternalCalendarCreateDialog.build -> QhFormHost({ -> presentation: 'dialog' |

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

## tags

- 呈现：`choiceDialog`
- Android：main/java/com/qinghui/tasks/QhTaskEditor.kt、QhTaskEditorTagDialog
- Harmony：pages/TaskEditorPage.ets、QhProjectTagsDialog
- 入口/返回检查：source=初始确认目标或选择值；firstFrame=标题与可执行动作；applied=单次确认的结果；returned=取消或系统返回保持旧值

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `task.edit.tags` | 编辑 → 标签 | `formDialog` | QhTaskEditor.kt#QhTaskEditor -> if (showTagPicker) { -> QhTaskEditorTagDialog(<br>QhTaskEditorAdvanced.kt#QhTaskEditorTagDialog -> QhAlertDialog( | pages/TaskEditorPage.ets#TaskEditorPage.build -> if (this.showTagPicker) { -> QhProjectTagsDialog(<br>components/QhProjectTagsDialog.ets#QhProjectTagsDialog.build -> QhFormHost({ -> presentation: 'dialog' |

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
| `task.overdue.postpone` | 今天 → 已过期 → 顺延到今天 | `inline` | TaskPage.kt#TaskPageContent -> onMoveOverdue(overdue, actualToday)<br>TaskPage.kt#TaskPageContent -> TaskSectionHeader( | pages/Index.ets#Index.taskListContent -> TaskListView({ -> onPostponeOverdue: () => { |
| `task.today.complete` | 今天 → 勾选任务完成或撤销 | `inline` | TaskPage.kt#TaskPageRow -> QhTaskRow( -> onToggle = { | pages/Index.ets#Index.taskListContent -> TaskListView({ -> onToggleTask: (task: Task) => { |
| `task.today.menu` | 今天 → 页头更多操作 | `menu` | TaskPage.kt#TaskPageHeader -> TaskOverflowMenu(<br>TaskPage.kt#TaskOverflowMenu -> QhMenu( | components/TaskPageHeader.ets#TaskPageHeader.normalHeader -> QhMenu({ |
| `task.today.open` | 今天 → 轻触任务行打开详情 | `taskDetail` | TaskPage.kt#TaskPageRow -> actions.onEdit(task)<br>TaskEditorHost.kt#TaskEditorHost -> QhTaskEditor(<br>QhTaskEditor.kt#QhTaskEditor -> QhTaskDetailSheet( | pages/Index.ets#Index.taskListContent -> onEditTask: (task: Task) => { -> this.openEditor(task)<br>pages/Index.ets#Index.taskDetail -> TaskEditorPage({<br>pages/TaskEditorPage.ets#TaskEditorPage.build -> QhTaskDetailSheet({ |
| `task.today.plan` | 今天 → 安排今天 | `childPage` | TaskPage.kt#TaskPageHeader -> onPlanToday<br>MainActivity.kt#QinghuiApp -> PlanningScreensHost(<br>PlanningScreensHost.kt#PlanningScreensHost -> PageTransition(visible = state.showTodayPlan) { -> DayPlanScreen(<br>PageTransition.kt#PageTransition -> QhChildPageHost( | pages/Index.ets#Index.homeDestination -> TaskPageHeader({ -> onPlanToday: () => { this.pathStack.pushPathByName('dayPlan'<br>pages/Index.ets#Index.pageMap -> NavDestination() |
| `task.today.review` | 今天 → 每周回顾 | `childPage` | TaskPage.kt#TaskPageHeader -> onWeeklyReview<br>MainActivity.kt#QinghuiApp -> PlanningScreensHost(<br>PlanningScreensHost.kt#PlanningScreensHost -> PageTransition(visible = state.showWeeklyReview) { -> WeeklyReviewScreen(<br>PageTransition.kt#PageTransition -> QhChildPageHost( | pages/Index.ets#Index.homeDestination -> TaskPageHeader({ -> onWeeklyReview: () => { this.pathStack.pushPathByName('weeklyReview'<br>pages/Index.ets#Index.pageMap -> NavDestination() |
| `task.today.search` | 今天 → 页头搜索当前范围或全部清单 | `inlineSearch` | TaskPage.kt#TaskPageHeader -> if (searchOpen) { -> SearchInputAndScope( | pages/Index.ets#Index.homeDestination -> TaskPageHeader({ -> onSearch: () => {<br>pages/Index.ets#Index.inlineSearch -> QhInlineSearchBar({ |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## todaymenu

- 呈现：`menu`
- Android：main/java/com/qinghui/tasks/TaskPage.kt、TaskOverflowMenu
- Harmony：components/TaskPageHeader.ets、QhMenu
- 入口/返回检查：source=菜单对应记录与触发按钮；firstFrame=菜单的锚点与点按区域；selected=只作用于所选记录；returned=关闭后焦点和原选择

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `todaymenu.multiSelect` | 今天更多操作 → 多选任务 | `menu` | TaskPage.kt#TaskOverflowMenu -> QhMenu( -> label = "多选任务" | components/TaskPageHeader.ets#TaskPageHeader.menuItems -> label: '多选任务'<br>components/TaskPageHeader.ets#TaskPageHeader.normalHeader -> QhMenu({ -> items: this.menuItems() |
| `todaymenu.weeklyReview` | 今天更多操作 → 每周回顾 | `menu` | TaskPage.kt#TaskOverflowMenu -> QhMenu( -> QhMenuOption("每周回顾" | components/TaskPageHeader.ets#TaskPageHeader.menuItems -> label: '每周回顾'<br>components/TaskPageHeader.ets#TaskPageHeader.normalHeader -> QhMenu({ -> items: this.menuItems() |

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
| `trash.restore` | 最近删除 → 恢复任务 | `inline` | RecentlyDeletedScreen.kt#RecentlyDeletedScreen -> restore(task, original)<br>RecentlyDeletedScreen.kt#RecentlyDeletedScreen -> QhTextButton( | pages/RecentlyDeletedPage.ets#RecentlyDeletedPage.restoreLocation -> this.restore(task, task.projectId)<br>pages/RecentlyDeletedPage.ets#RecentlyDeletedPage.build -> QhTextButton({ |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## upcoming

- 呈现：`taskHome`
- Android：main/java/com/qinghui/tasks/MainActivity.kt、TaskPageContent
- Harmony：pages/Index.ets、TaskListView
- 入口/返回检查：source=从侧栏点实际范围；settled=选中项、标题、结果对应；returned=系统返回落点；restored=重开后所选范围

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `task.upcoming.complete` | 未来 7 天 → 勾选任务完成或撤销 | `inline` | TaskPage.kt#TaskPageRow -> QhTaskRow( -> onToggle = { | pages/Index.ets#Index.taskListContent -> TaskListView({ -> onToggleTask: (task: Task) => { |
| `task.upcoming.menu` | 未来 7 天 → 页头更多操作 | `menu` | TaskPage.kt#TaskPageHeader -> TaskOverflowMenu(<br>TaskPage.kt#TaskOverflowMenu -> QhMenu( | components/TaskPageHeader.ets#TaskPageHeader.normalHeader -> QhMenu({ |
| `task.upcoming.open` | 未来 7 天 → 轻触任务行打开详情 | `taskDetail` | TaskPage.kt#TaskPageRow -> actions.onEdit(task)<br>TaskEditorHost.kt#TaskEditorHost -> QhTaskEditor(<br>QhTaskEditor.kt#QhTaskEditor -> QhTaskDetailSheet( | pages/Index.ets#Index.taskListContent -> onEditTask: (task: Task) => { -> this.openEditor(task)<br>pages/Index.ets#Index.taskDetail -> TaskEditorPage({<br>pages/TaskEditorPage.ets#TaskEditorPage.build -> QhTaskDetailSheet({ |
| `task.upcoming.search` | 未来 7 天 → 页头搜索当前范围或全部清单 | `inlineSearch` | TaskPage.kt#TaskPageHeader -> if (searchOpen) { -> SearchInputAndScope( | pages/Index.ets#Index.homeDestination -> TaskPageHeader({ -> onSearch: () => {<br>pages/Index.ets#Index.inlineSearch -> QhInlineSearchBar({ |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## weekWidget

- 呈现：`systemWidget`
- Android：main/AndroidManifest.xml、.WeekCalendarWidgetProvider
- Harmony：../resources/base/profile/form_config.json、week_calendar
- 入口/返回检查：source=系统卡片入口与对象；settled=已到达对应任务或快速录入；returned=按平台返回约定结束

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `weekWidget.openCalendar` | 周历小组件 → 打开日历 | `systemWidget` | WeekCalendarWidgetProvider.kt#updateWidget -> views.setOnClickPendingIntent(R.id.week_widget_root | widgets/WeekTasksCard.ets#WeekTasksCard.openCalendar -> postCardAction(this |
| `weekWidget.quickAdd` | 周历小组件 → 快速录入 | `systemWidget` | WeekCalendarWidgetProvider.kt#updateWidget -> R.id.week_widget_add_hit<br>WeekCalendarWidgetProvider.kt#updateWidget -> views.setOnClickPendingIntent( | widgets/WeekTasksCard.ets#WeekTasksCard.openQuickAdd -> postCardAction(this |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## widget

- 呈现：`systemWidget`
- Android：main/AndroidManifest.xml、.TodayTasksWidgetProvider
- Harmony：../resources/base/profile/form_config.json、./ets/widgets/TodayTasksCard.ets
- 入口/返回检查：source=系统卡片入口与对象；settled=已到达对应任务或快速录入；returned=按平台返回约定结束

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `widget.openTask` | 今天小组件 → 打开任务 | `systemWidget` | TodayTasksWidgetProvider.kt#updateWidget -> views.setPendingIntentTemplate(R.id.today_widget_list | widgets/TodayTasksCard.ets#TodayTasksCard.openTask -> postCardAction(this |
| `widget.openToday` | 今天小组件 → 打开今天 | `systemWidget` | TodayTasksWidgetProvider.kt#updateWidget -> views.setOnClickPendingIntent(R.id.today_widget_root | widgets/TodayTasksCard.ets#TodayTasksCard.openToday -> postCardAction(this |
| `widget.quickAdd` | 今天小组件 → 快速录入 | `systemWidget` | TodayTasksWidgetProvider.kt#updateWidget -> views.setOnClickPendingIntent(R.id.today_widget_add_hit | widgets/TodayTasksCard.ets#TodayTasksCard.openQuickAdd -> postCardAction(this |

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
| `task.completed.toggle` | 任务页 → 已完成分组展开或收起 | `inline` | TaskPage.kt#TaskPageContent -> onToggle = if (completedCollapsible)<br>TaskPage.kt#TaskPageContent -> TaskSectionHeader( | pages/Index.ets#Index.taskListContent -> TaskListView({ -> onToggleCompleted: () => { |
| `task.quickActions` | 长按任务 → 快捷操作 | `inputSheet` | QinghuiShellDialogs.kt#QinghuiQuickActionHost -> TaskQuickActionsSheet(<br>TaskQuickActionsSheet.kt#TaskQuickActionsSheet -> QhBottomFormHost( | pages/Index.ets#Index.quickActions -> TaskQuickActionsSheet(<br>components/TaskQuickActionsSheet.ets#TaskQuickActionsSheet.build -> QhFormHost({ -> presentation: 'sheet' |
| `task.sort` | 任务 → 排序 | `choiceDialog` | QinghuiShellDialogs.kt#QinghuiTaskSortDialogHost -> TaskSortDialog(<br>TaskPageComponents.kt#TaskSortDialog -> QhAlertDialog( | pages/Index.ets#Index.mainShell -> if (this.taskSortSheetOpen) { -> QhChoiceDialog(<br>components/QhChoiceDialog.ets#QhChoiceDialog.build -> QhFormHost({ -> presentation: 'dialog' |
| `task.work.complete` | 清单 → 勾选任务完成或撤销 | `inline` | TaskPage.kt#TaskPageRow -> QhTaskRow( -> onToggle = { | pages/Index.ets#Index.taskListContent -> TaskListView({ -> onToggleTask: (task: Task) => { |
| `task.work.menu` | 清单 → 页头更多操作 | `menu` | TaskPage.kt#TaskPageHeader -> TaskOverflowMenu(<br>TaskPage.kt#TaskOverflowMenu -> QhMenu( | components/TaskPageHeader.ets#TaskPageHeader.normalHeader -> QhMenu({ |
| `task.work.open` | 清单 → 轻触任务行打开详情 | `taskDetail` | TaskPage.kt#TaskPageRow -> actions.onEdit(task)<br>TaskEditorHost.kt#TaskEditorHost -> QhTaskEditor(<br>QhTaskEditor.kt#QhTaskEditor -> QhTaskDetailSheet( | pages/Index.ets#Index.taskListContent -> onEditTask: (task: Task) => { -> this.openEditor(task)<br>pages/Index.ets#Index.taskDetail -> TaskEditorPage({<br>pages/TaskEditorPage.ets#TaskEditorPage.build -> QhTaskDetailSheet({ |
| `task.work.search` | 清单 → 页头搜索当前范围或全部清单 | `inlineSearch` | TaskPage.kt#TaskPageHeader -> if (searchOpen) { -> SearchInputAndScope( | pages/Index.ets#Index.homeDestination -> TaskPageHeader({ -> onSearch: () => {<br>pages/Index.ets#Index.inlineSearch -> QhInlineSearchBar({ |
| `task.work.selection` | 清单 → 更多操作 → 多选任务 | `inline` | MainActivity.kt#QinghuiApp -> organization.start()<br>MainActivity.kt#QinghuiApp -> TaskOrganizationHeader( | pages/Index.ets#Index.homeDestination -> TaskPageHeader({ -> onSelectTasks: () => {<br>pages/Index.ets#Index.homeDestination -> QhTaskBatchBar({ |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## workspaceResults

- 呈现：`inlineSearch`
- Android：main/java/com/qinghui/tasks/MainActivity.kt、WorkspaceSearchResults
- Harmony：pages/Index.ets、TaskSearchPage
- 入口/返回检查：source=原页面、筛选与查询；settled=切范围只更新结果，两个区段均可点；returned=保留原范围或返回实际来源

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `search.openList` | 搜索结果 → 打开清单 | `taskHome` | GlobalTaskSearch.kt#WorkspaceSearchResults -> onProject(project, null)<br>MainActivity.kt#QinghuiApp -> TaskPageContent( | pages/TaskSearchPage.ets#TaskSearchPage.projectResults -> this.onOpenList(project.id, '')<br>pages/Index.ets#Index.taskListContent -> TaskListView({ |
| `search.openTag` | 搜索结果 → 打开标签 | `taskHome` | GlobalTaskSearch.kt#WorkspaceSearchResults -> onProject(project, tag)<br>MainActivity.kt#QinghuiApp -> TaskPageContent( | pages/TaskSearchPage.ets#TaskSearchPage.globalResults -> this.onOpenList(tag.projectId, tag.id)<br>pages/Index.ets#Index.taskListContent -> TaskListView({ |
| `search.openTask` | 搜索结果 → 打开任务 | `taskDetail` | GlobalTaskSearch.kt#WorkspaceSearchResults -> onTask(task)<br>TaskEditorHost.kt#TaskEditorHost -> QhTaskEditor(<br>QhTaskEditor.kt#QhTaskEditor -> QhTaskDetailSheet( | pages/TaskSearchPage.ets#TaskSearchPage.globalResults -> this.onOpenTask(task.id)<br>pages/Index.ets#Index.taskDetail -> TaskEditorPage({<br>pages/TaskEditorPage.ets#TaskEditorPage.build -> QhTaskDetailSheet({ |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条

## year

- 呈现：`inline`
- Android：main/java/com/qinghui/tasks/CalendarPage.kt、QhCalendarYearView
- Harmony：components/CalendarWorkspace.ets、QhCalendarYearView
- 入口/返回检查：source=父页面、选中项与滚动；held=可直接拖动时的中间位置；settled=更新后的内容和结果；returned=关闭或退出局部状态后恢复父页

| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |
| --- | --- | --- | --- | --- |
| `year.selectMonth` | 年历 → 轻触月份回到月历 | `inline` | CalendarPage.kt#CalendarPageContent -> QhCalendarYearView( -> onSelectMonth = onYearMonthSelect | components/CalendarWorkspace.ets#CalendarWorkspace.yearView -> QhCalendarYearView({ -> this.onOpenMonth(month) |

- 状态检查：空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条
