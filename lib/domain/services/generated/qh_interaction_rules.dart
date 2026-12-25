// GENERATED CODE - DO NOT MODIFY BY HAND.
// Source: design/parity/interaction-rules.json, design/tokens.json
// Shared interaction rules and cross-platform interaction cases.

abstract final class QhInteractionRulesData {
  static const Map<String, Object?> rules = <String, Object?>{
    "version": 1,
    "schedule": <String, Object?>{"moveSameDayEndWithStart": true},
    "month": <String, Object?>{
      "expandAdjacentDate": false,
      "keepExpansionAnchor": true,
    },
    "calendarMonth": <String, Object?>{
      "taskLimitMin": 3,
      "taskLimitMax": 6,
      "taskLimitDefault": 5,
      "titleChars": <int>[4, 6, 8],
      "barGap": 1,
      "barPadding": 1.5,
      "barStripe": 1.5,
      "barCorner": 3,
      "stripeCorner": 1,
      "overflowBadgeWidth": 16,
      "overflowBadgeAlpha": 0.1,
      "titleMinFont": 5.5,
      "titleLineFactor": 1.2,
      "titleVerticalInset": 2,
      "titlePreferredFont": 9,
      "cellDateReserve": 34,
      "cellPadding": 2,
      "titleInset": 3,
      "dotSize": 5,
      "dotSpacing": 3,
      "dotGap": 9,
      "maxDots": 3,
    },
    "feedback": <String, Object?>{
      "shortMillis": 4000,
      "completionMillis": 1500,
      "completionHoldMillis": 420,
      "completionTimeoutMillis": 3000,
      "completionBusyLabel": "正在完成",
    },
    "pullRefresh": <String, Object?>{
      "indicatorHeight": 32,
      "triggerDistance": 48,
      "maxDistance": 96,
      "resistance": 0.65,
    },
    "spinner": <String, Object?>{
      "diameter": 18,
      "strokeWidth": 2,
      "sweepDegrees": 250,
      "cycleMillis": 900,
    },
    "agentWait": <String, Object?>{
      "delayMillis": 150,
      "cycleMillis": 900,
      "stepMillis": 300,
    },
    "taskDetail": <String, Object?>{"readingCap": 0.78, "draftCap": 0.95},
    "scrim": <String, Object?>{
      "surfaces": <String, Object?>{
        "bottomSheet": <String, Object?>{
          "statusBar": true,
          "navigationBar": false,
          "alpha": "overlay",
        },
        "dialog": <String, Object?>{
          "statusBar": true,
          "navigationBar": true,
          "alpha": "overlay",
        },
        "taskDetail": <String, Object?>{
          "statusBar": true,
          "navigationBar": false,
          "alpha": "taskDetail",
        },
        "drawer": <String, Object?>{
          "statusBar": true,
          "navigationBar": true,
          "alpha": "overlay",
        },
        "bottomMenu": <String, Object?>{
          "statusBar": true,
          "navigationBar": false,
          "alpha": "overlay",
        },
        "systemDialog": <String, Object?>{
          "statusBar": true,
          "navigationBar": true,
          "alpha": "overlay",
        },
      },
    },
    "settings": <String, Object?>{
      "home": <String, Object?>{
        "preferencesTitle": "偏好设置",
        "dataTitle": "账号与数据",
        "pages": <String, Object?>{
          "appearance": "外观",
          "mainTabs": "底栏页面",
          "calendarDisplay": "月视图显示",
          "completedOptions": "已完成任务",
          "recentlyDeletedOptions": "最近删除",
          "sync": "同步与备份",
          "externalCalendars": "外部日历订阅",
          "about": "关于清辉清单",
        },
      },
      "completedModes": <String, Object?>{
        "show": <String, Object?>{
          "title": "展开",
          "description": "已完成任务始终显示在列表中",
        },
        "collapse": <String, Object?>{
          "title": "折叠",
          "description": "仅显示已完成数量，点击后展开",
        },
        "hide": <String, Object?>{
          "title": "隐藏",
          "description": "从任务和日历列表中隐藏，数据仍然保留",
        },
      },
    },
    "accountSync": <String, Object?>{
      "switchEntry": "切换账号",
      "logoutEntry": "退出登录",
      "switchConfirmTitle": "切换清辉账号？",
      "switchConfirmBody":
          "切换前会先尝试同步当前账号；只有同步成功且没有冲突时才会清理本机旧账号数据。若旧服务器无法连接，可取消并先导出备份，或再次确认强制切换。",
      "switchConfirmAction": "同步并切换",
      "logoutConfirmTitle": "退出并清理本机数据？",
      "logoutConfirmBody":
          "会先尝试同步当前账号；成功后退出会话并清理本机旧账号任务、筛选器和元数据。若服务器无法连接，可取消并先导出备份，或再次确认强制退出。",
      "logoutConfirmAction": "同步并退出",
      "offlineLogoutTitle": "旧账号无法同步",
      "offlineSwitchTitle": "覆盖本机旧账号数据并切换？",
      "offlineWarningTemplate":
          "当前账号的服务器无法连接或仍有未同步数据。仍然{action}会清除本机旧账号的任务、待同步编辑和缓存，且无法恢复。若数据仍需保留，请取消并先导出备份。",
      "offlineLogoutAction": "仍然退出",
      "offlineSwitchAction": "仍然切换",
      "offlineMessageTemplate": "旧账号未同步：{detail}。可确认清除本机旧账号数据后{action}。",
      "offlineDefaultDetail": "旧服务器暂时无法连接",
      "offlinePendingDetail": "仍有未同步数据或冲突",
      "logoutSuccess": "已退出并清理本机旧账号数据",
      "forcedLogoutSuccess": "旧账号未完成同步；已退出并清理本机旧账号数据",
      "offlineLogoutCancelled": "已取消退出，本机数据未改变",
      "offlineSwitchCancelled": "已取消切换，本机数据未改变",
      "switchProgress": "正在同步旧账号并切换…",
      "logoutProgress": "正在退出账号…",
      "forcedLogoutProgress": "正在清理本机旧账号数据…",
      "forcedSwitchProgress": "正在清理本机旧账号数据并切换…",
    },
    "trashLifecycle": <String, Object?>{
      "retentionTitle": "保留时间",
      "retentionDescription": "超过保留时间后，任务会从最近删除中移除。",
      "defaultRetentionDays": 30,
      "retentionOptions": <Map<String, Object?>>[
        <String, Object?>{"days": 7, "label": "7 天"},
        <String, Object?>{"days": 30, "label": "30 天"},
        <String, Object?>{"days": 90, "label": "90 天"},
        <String, Object?>{"days": 0, "label": "永久"},
      ],
      "deleteAction": "删除",
      "deleteTitle": "删除这条任务？",
      "deleteBodyTemplate": "「%s」将从最近删除中移除，之后无法恢复。",
      "deletedMessageTemplate": "已删除「%s」",
      "undoAction": "撤销",
      "undoFailed": "任务已同步，无法撤销",
      "loadingText": "正在读取最近删除…",
      "emptyText": "没有最近删除的任务。",
      "originalMissing": "原清单已移除",
      "restoringLabel": "恢复中…",
      "deletingLabel": "删除中…",
      "restoreSuccessTemplate": "已恢复「{title}」到{project}",
      "restoreFailure": "无法恢复到该清单，请选择仍可用的清单。",
      "deleteFailure": "删除失败，请重试。",
      "restorePickerTitle": "选择恢复到的清单",
      "readError": "无法读取最近删除，请重试。",
      "retryRead": "重试读取",
      "showMore": "显示更多",
      "pendingSyncTemplate": "%d 项还原待同步",
      "syncNow": "立即同步",
      "selectAction": "多选",
      "exitSelection": "退出多选",
      "selectedCountTemplate": "已选 %d 项",
      "selectAll": "全选",
      "deselectAll": "取消全选",
      "batchDeleteTitleTemplate": "删除选中的 %d 项任务？",
      "batchDeleteActionTemplate": "删除 %d 项",
      "batchDeleteBody": "这些任务将从最近删除中移除，之后无法恢复。",
      "batchDeletedMessageTemplate": "已删除 %d 项任务",
      "batchDeletingLabel": "正在删除…",
    },
    "forbiddenCalls": <String, Object?>{
      "harmony": <Object?>[
        <String>[
          "components/QhNavigation.ets#QhBottomBar.item",
          ".animation(",
          ".animateTo(",
        ],
      ],
    },
    "consumers": <String, Object?>{
      "android": <Object?>[
        <String>[
          "AgentConversationViewport.kt#observeViewport",
          "QhInteractionRules.agentFollowLatest(",
        ],
        <String>[
          "QhTaskDetailSheet.kt#QhTaskDetailSheet",
          "QhInteractionRules.taskDetailCompactCap(",
          "QhInteractionRules.taskDetailScrimAlpha(scrimReveal.value, progress)",
        ],
        <String>[
          "SettingsHome.kt#SettingsShortcutGrid",
          "QhInteractionRules.settingsShortcutGridColumns(",
        ],
        <String>["SettingsHome.kt", "QhInteractionRules.settingsHomeLabel("],
        <String>[
          "SettingsHome.kt#SettingsHome",
          "QhInteractionRules.settingsHomeSectionTitle(",
        ],
        <String>[
          "appearance/AppearanceSettingsScreen.kt",
          "QhInteractionRules.settingsHomeLabel(\"appearance\")",
        ],
        <String>[
          "ExternalCalendarScreen.kt",
          "QhInteractionRules.settingsHomeLabel(\"externalCalendars\")",
        ],
        <String>[
          "SettingsShellHost.kt",
          "QhInteractionRules.settingsHomeLabel(\"about\")",
        ],
        <String>[
          "AppPreferences.kt",
          "QhInteractionRules.settingsCompletedModeTitle(",
          "QhInteractionRules.settingsCompletedModeDescription(",
        ],
        <String>[
          "CalendarDisplay.kt",
          "QhInteractionRules.calendarMonthTaskLimit(",
          "QhInteractionRules.calendarMonthTitleChars(",
        ],
        <String>[
          "design/QhCalendarMonthGrid.kt#QhCalendarTaskMarks",
          "QhInteractionRules.calendarMonthCellSlotCount(",
          "QhInteractionRules.calendarMonthVisibleTaskCount(",
          "QhInteractionRules.calendarMonthOverflowCount(",
          "QhInteractionRules.calendarMonthShowsTaskBars(",
          "QhInteractionRules.calendarOverflowBadgeWidth",
          "QhInteractionRules.calendarOverflowBadgeAlpha",
          "QhInteractionRules.calendarMonthTitleFontSize(",
        ],
        <String>[
          "CalendarMonthView.kt#calendarMonthCellSlotHeight",
          "QhInteractionRules.calendarMonthCellSlotHeight(",
        ],
        <String>[
          "CalendarProjection.kt#projectMonthTasks",
          "QhInteractionRules.calendarMonthEntrySortKey(",
        ],
        <String>[
          "QuickDateTimeSheet.kt#QuickDateTimeSheet",
          "QhInteractionRules.scheduleEndAfterStart(",
          "QhInteractionRules.scheduleRangeAllowed(",
          "onSelect = ::selectStart",
          "else selectStart(it)",
        ],
        <String>[
          "QuickAddDialog.kt#quickScheduleValue",
          "QhInteractionRules.scheduleToolLabel(",
        ],
        <String>[
          "QuickAddDialog.kt#QuickAddDialog",
          "Modifier.widthIn(max = QhControl.taskScheduleToolMaxWidth)",
        ],
        <String>[
          "QhTaskEditor.kt#QhTaskEditor",
          "value = quickScheduleValue(date, time, endTime, rangeAllDay, endDate)",
        ],
        <String>[
          "design/QhCalendarMonthPager.kt#QhCalendarMonthPager",
          "QhInteractionRules.expandedMonthDate(",
          "QhInteractionRules.monthExpansionAnchor(",
        ],
        <String>[
          "QhBottomFormHost.kt#QhBottomFormHost",
          "QhControlPolicy.formEnterMillis",
        ],
        <String>[
          "design/QhPullToRefresh.kt",
          "QhInteractionRules.pullRefreshIndicatorHeight",
          "QhInteractionRules.pullRefreshTriggerDistance",
          "QhInteractionRules.pullRefreshMaxDistance",
          "QhInteractionRules.pullRefreshResistance",
        ],
        <String>[
          "design/QhProgress.kt",
          "QhInteractionRules.spinnerDiameter",
          "QhInteractionRules.spinnerStrokeWidth",
          "QhInteractionRules.spinnerSweepDegrees",
          "QhInteractionRules.spinnerCycleMillis",
        ],
        <String>[
          "commands/TaskCommandPlanner.kt#planTaskCompletion",
          "QhInteractionRules.completionTarget(",
        ],
        <String>[
          "CompletedTasksArchiveScreen.kt#CompletedTasksArchiveScreen",
          "QhInteractionRules.completedInCurrentWeek(",
        ],
        <String>[
          "TaskPage.kt#TaskPageContent",
          "QhInteractionRules.completionTimeoutMillis",
        ],
        <String>[
          "TaskCompletionMotion.kt",
          "QhInteractionRules.completionHoldMillis",
        ],
        <String>[
          "design/QhTaskRow.kt",
          "QhInteractionRules.completionBusyLabel",
        ],
        <String>[
          "RecentlyDeletedScreen.kt#RecentlyDeletedScreen",
          "QhInteractionRules.trashRestoreSuccess(",
        ],
        <String>[
          "design/QhSyncSettings.kt",
          "QhInteractionRules.accountSwitchEntry",
          "QhInteractionRules.accountSwitchConfirmTitle",
          "QhInteractionRules.accountLogoutConfirmTitle",
          "QhInteractionRules.accountOfflineWarning(",
        ],
        <String>[
          "sync/SyncController.kt",
          "QhInteractionRules.accountIdentityChanges(",
          "QhInteractionRules.accountSyncRequiresRiskConfirmation(",
        ],
        <String>[
          "sync/SyncPresentation.kt",
          "QhInteractionRules.accountOfflineMessage(",
        ],
      ],
      "harmony": <Object?>[
        <String>[
          "components/AgentPage.ets#AgentPage.messageList",
          "QhInteractionRules.agentFollowLatest(",
        ],
        <String>[
          "pages/Index.ets#Index.updateKeyboardAvoidMode",
          "KeyboardAvoidMode.NONE :",
        ],
        <String>[
          "components/AgentPage.ets#AgentPage.messageList",
          "this.listViewportHeight = height",
        ],
        <String>[
          "pages/Index.ets#Index.onBackPress",
          "this.agentComposerActive",
        ],
        <String>[
          "components/AgentPage.ets#AgentPage.composer",
          "stopBackPress: false",
        ],
        <String>[
          "pages/Index.ets",
          "!(this.activeSection === MainSection.assistant && this.agentPageOpen)",
        ],
        <String>[
          "pages/Index.ets",
          "keyboardHeightPx: this.assistantComposerOwnsKeyboard()",
        ],
        <String>[
          "components/AgentPage.ets#AgentPage.messageList",
          ".stackFromEnd(this.followLatest)",
        ],
        <String>[
          "agent/AgentConversationViewport.ets#AgentConversationViewport.keyboardInset",
          "rawKeyboardHeightVp",
        ],
        <String>[
          "agent/AgentConversationViewport.ets#AgentConversationViewport.contentOverflows",
          "return scrollOffsetVp > 0.5 || startIndex > 0 || endIndex < lastIndex",
        ],
        <String>[
          "agent/AgentConversationViewport.ets#AgentReadingAnchor.capture",
          "this.indexValue = index",
        ],
        <String>[
          "agent/AgentConversationViewport.ets#AgentReadingAnchor.resolveIndex",
          "return messageIds.indexOf(this.idValue)",
        ],
        <String>[
          "agent/AgentConversationViewport.ets#AgentReadingAnchor.extraOffsetVp",
          "return -this.offsetValue",
        ],
        <String>[
          "components/AgentPage.ets#AgentPage.restoreReadingAnchor",
          "LengthMetrics.vp(this.readingAnchor.extraOffsetVp())",
        ],
        <String>[
          "pages/Index.ets#Index.requestKeyboardHide",
          "this.scheduleKeyboardFinishFallback()",
        ],
        <String>[
          "components/QhNavigation.ets#QhBottomBar.item",
          "QhBottomSelection(",
        ],
        <String>[
          "components/QhTaskDetailSheet.ets#QhTaskDetailSheet.detailScrimAlpha",
          "QhInteractionRules.taskDetailScrimAlpha(",
        ],
        <String>[
          "components/QhTaskDetailSheet.ets#QhTaskDetailSheet.compactCap",
          "QhInteractionRules.taskDetailCompactCap(",
        ],
        <String>[
          "components/QhSettingsHome.ets#QhSettingsHome.group",
          "QhInteractionRules.settingsShortcutGridColumns(",
        ],
        <String>[
          "components/QhSettingsHome.ets",
          "QhInteractionRules.settingsHomeLabel(",
          "QhInteractionRules.settingsHomeSectionTitle(",
        ],
        <String>[
          "pages/SettingsPlaceholderPage.ets#SettingsPlaceholderPage.optionsPageTitle",
          "QhInteractionRules.settingsHomeLabel(",
        ],
        <String>[
          "data/AppPreferences.ets",
          "QhInteractionRules.calendarMonthTitleChars(",
        ],
        <String>[
          "components/QhCalendarMonthGrid.ets#QhCalendarMonthGrid.slotCount",
          "QhInteractionRules.calendarMonthCellSlotCount(",
        ],
        <String>[
          "components/QhCalendarMonthGrid.ets#QhCalendarMonthGrid.taskBar",
          "QhInteractionRules.calendarOverflowBadgeWidth",
          "QhInteractionRules.calendarOverflowBadgeAlpha",
        ],
        <String>[
          "components/QhCalendarMonthGrid.ets#QhCalendarMonthGrid.visibleCount",
          "QhInteractionRules.calendarMonthVisibleTaskCount(",
        ],
        <String>[
          "components/QhCalendarMonthGrid.ets#QhCalendarMonthGrid.overflowCount",
          "QhInteractionRules.calendarMonthOverflowCount(",
        ],
        <String>[
          "components/QhCalendarMonthGrid.ets#QhCalendarMonthGrid.showTaskBars",
          "QhInteractionRules.calendarMonthShowsTaskBars(",
        ],
        <String>[
          "components/QhCalendarMonthGrid.ets#QhCalendarMonthGrid.slotHeight",
          "QhInteractionRules.calendarMonthCellSlotHeight(",
        ],
        <String>[
          "components/QhCalendarMonthGrid.ets#QhCalendarMonthGrid.taskFontSize",
          "QhInteractionRules.calendarMonthTitleFontSize(",
        ],
        <String>[
          "data/CalendarViewLogic.ets",
          "QhInteractionRules.calendarMonthEntrySortKey(",
        ],
        <String>[
          "pages/AppearancePage.ets",
          "QhInteractionRules.settingsHomeLabel('appearance')",
        ],
        <String>[
          "pages/ExternalCalendarPage.ets",
          "QhInteractionRules.settingsHomeLabel('externalCalendars')",
        ],
        <String>[
          "pages/SyncSettingsPage.ets#SyncSettingsPage.build",
          "QhInteractionRules.settingsHomeLabel('sync')",
        ],
        <String>[
          "pages/Index.ets#Index.aboutNotice",
          "QhInteractionRules.settingsHomeLabel('about')",
        ],
        <String>[
          "pages/SettingsPlaceholderPage.ets#SettingsPlaceholderPage.completedLabel",
          "QhInteractionRules.settingsCompletedModeTitle(",
        ],
        <String>[
          "pages/SettingsPlaceholderPage.ets#SettingsPlaceholderPage.completedDescription",
          "QhInteractionRules.settingsCompletedModeDescription(",
        ],
        <String>[
          "components/QhContentDialog.ets#QhContentDialog.card",
          ".scrollBar(BarState.Off)",
          "QhButton(",
        ],
        <String>[
          "pages/Index.ets#Index.inlineSearch",
          ".id('qh-inline-search-overlay')",
          "sourceRevision: this.searchSourceRevision",
          ".visibility(this.searchOpen ? Visibility.Visible : Visibility.Hidden)",
        ],
        <String>[
          "pages/TaskSearchPage.ets#TaskSearchPage.onSourceReloaded",
          "this.load();",
        ],
        <String>[
          "components/QhTaskDetailSheet.ets#QhTaskDetailSheet.build",
          ".opacity(this.detailScrimAlpha())",
        ],
        <String>[
          "components/QhTaskDetailSheet.ets#QhTaskDetailSheet.start",
          "this.dragging = this.allowExpansion && this.dragEnabled",
        ],
        <String>[
          "components/QhPullToRefresh.ets",
          "QhInteractionRules.pullRefreshIndicatorHeight",
          "QhInteractionRules.pullRefreshTriggerDistance",
          "QhInteractionRules.pullRefreshMaxDistance",
          "QhInteractionRules.pullRefreshResistance",
        ],
        <String>[
          "components/QhSpinner.ets",
          "QhInteractionRules.spinnerDiameter",
          "QhInteractionRules.spinnerStrokeWidth",
          "QhInteractionRules.spinnerSweepDegrees",
          "QhInteractionRules.spinnerCycleMillis",
        ],
        <String>[
          "pages/TaskEditorPage.ets#TaskEditorPage.build",
          "ready: this.loaded || this.loadFailed",
        ],
        <String>[
          "pages/TaskEditorPage.ets#TaskEditorPage.build",
          "allowExpansion: !this.newDraft, dragEnabled: this.headerMenu.length === 0",
        ],
        <String>[
          "components/QhTaskDetailSheet.ets#QhTaskDetailSheet.build",
          ".focusable(true).focusOnTouch(false).defaultFocus(true)",
        ],
        <String>[
          "components/QhCaretDocument.ets#QhCaretDocument.build",
          ".focusOnTouch(this.editing).enableKeyboardOnFocus(this.editing)",
        ],
        <String>[
          "pages/TaskEditorPage.ets#TaskEditorPage.editorHeaderMenu",
          "initialFocus: this.headerMenuFocus",
        ],
        <String>[
          "components/QhMenu.ets#QhFieldMenuOverlay.focusFirstItem",
          "if (!this.initialFocus) { return; }",
        ],
        <String>[
          "components/QhPrimitives.ets#QhIconButton.build",
          "this.onTap(event.source)",
        ],
        <String>[
          "pages/TaskEditorPage.ets#TaskEditorPage.toggleHeaderMenu",
          "source === SourceType.KEY || source === SourceType.JOYSTICK",
        ],
        <String>[
          "components/QuickAddDateTimeSheet.ets#QuickAddDateTimeSheet.selectStartDate",
          "QhInteractionRules.scheduleEndAfterStart(",
        ],
        <String>[
          "components/QuickAddDateTimeSheet.ets#QuickAddDateTimeSheet.updateDate",
          "this.selectStartDate(",
        ],
        <String>[
          "components/QuickAddDateTimeSheet.ets#QuickAddDateTimeSheet.build",
          "else { this.selectStartDate(date); }",
        ],
        <String>[
          "data/TaskScheduleDraft.ets",
          "QhInteractionRules.scheduleRangeAllowed(",
        ],
        <String>[
          "data/TaskScheduleDraft.ets",
          "QhInteractionRules.scheduleToolLabel(",
        ],
        <String>[
          "pages/TaskEditorPage.ets#TaskEditorPage.editorToolbar",
          "QhTaskToolButton(",
          "this.scheduleToolValue",
        ],
        <String>[
          "components/TaskQuickAddSheet.ets#TaskQuickAddSheet.toolRow",
          "QhTaskToolButton(",
          "this.dateTimeToolLabel",
          "maxWidth: QhControl.taskScheduleToolMaxWidth",
          "FlexWrap.Wrap",
        ],
        <String>[
          "pages/Index.ets#Index.selectCalendarDate",
          "QhInteractionRules.expandedMonthDate(",
        ],
        <String>[
          "components/QhCalendarMonthGrid.ets#QhCalendarMonthGrid.animateSelection",
          "QhInteractionRules.monthExpansionAnchor(",
        ],
        <String>[
          "components/QhModalFrame.ets#QhModalFrame.scheduleReveal",
          "QhControlPolicy.formEnterMillis",
          "QhInteractionRules.standardMillis",
        ],
        <String>[
          "pages/Index.ets#Index.toggleTask",
          "QhInteractionRules.completionTarget(",
          "setCompletionForTarget(",
        ],
        <String>[
          "pages/Index.ets#Index.taskListContent",
          "onToggleTask: (task: Task) => {",
          "else { this.toggleTask(task, true); }",
        ],
        <String>[
          "pages/Index.ets#Index.calendarPage",
          "onToggleTask: (task: Task) => { this.toggleTask(task); }",
        ],
        <String>[
          "pages/Index.ets#Index.inlineSearch",
          "onToggleTask: (task: Task) => { this.toggleTask(task); }",
        ],
        <String>[
          "pages/TaskSearchPage.ets#TaskSearchPage.scopedResults",
          "onToggle: () => { this.onToggleTask(task); }",
        ],
        <String>[
          "pages/Index.ets#Index.childContent",
          "onToggleTask: (task: Task) => { this.toggleTask(task); }",
        ],
        <String>[
          "pages/CompletedArchivePage.ets#CompletedArchivePage.build",
          "onToggle: () => { this.onToggleTask(task); }",
        ],
        <String>[
          "pages/Index.ets#Index.undoCompletion",
          "setCompletionForTarget(undo.target, false, undo.generation, undo.version)",
        ],
        <String>[
          "pages/Index.ets#Index.showSnackbar",
          "QhInteractionRules.shortFeedbackMillis",
        ],
        <String>[
          "pages/CompletedArchivePage.ets#CompletedArchivePage.archiveGroups",
          "QhInteractionRules.completedInCurrentWeek(",
        ],
        <String>[
          "components/TaskListView.ets",
          "QhInteractionRules.completionHoldMillis",
          "QhInteractionRules.completionTimeoutMillis",
        ],
        <String>["pages/Index.ets", "QhInteractionRules.completionHoldMillis"],
        <String>[
          "components/QhTaskRow.ets",
          "QhInteractionRules.completionBusyLabel",
        ],
        <String>[
          "pages/RecentlyDeletedPage.ets#RecentlyDeletedPage.restore",
          "QhInteractionRules.trashRestoreSuccess(",
        ],
        <String>[
          "pages/SyncSettingsPage.ets",
          "QhInteractionRules.accountSwitchEntry",
          "QhInteractionRules.accountSwitchConfirmTitle",
          "QhInteractionRules.accountLogoutConfirmTitle",
          "QhInteractionRules.accountOfflineWarning(",
        ],
        <String>[
          "data/SyncEngine.ets",
          "QhInteractionRules.accountIdentityChanges(",
          "QhInteractionRules.accountSyncRequiresRiskConfirmation(",
          "QhInteractionRules.accountOfflineMessage(",
        ],
      ],
    },
    "agentScroll": <String, Object?>{"followThresholdDp": 8},
  };
  static const Map<String, Object?> motion = <String, Object?>{
    "pressMs": 100,
    "quickMs": 140,
    "scrimMs": 140,
    "standardMs": 180,
    "emphasizedMs": 260,
    "sheetMs": 280,
    "typingMs": 1200,
  };
  static const Map<String, Object?> opacity = <String, Object?>{
    "disabled": 0.38,
    "pressed": 0.12,
    "overlay": 0.32,
    "taskDetailScrim": 0.28,
  };
  static const Map<String, Object?> control = <String, Object?>{
    "minTouch": 48,
    "menuWidth": 216,
    "menuMaxWidth": 304,
    "topBarHeight": 56,
    "bottomBarHeight": 64,
    "bottomIndicatorWidth": 56,
    "bottomIndicatorHeight": 28,
    "bottomBarIcon": 22,
    "drawerWidth": 328,
    "drawerShortcutWidth": 68,
    "drawerShortcutHeight": 72,
    "drawerShortcutLargeWidth": 104,
    "drawerShortcutLargeHeight": 92,
    "categoryBadgeMaxWidth": 94,
    "settingsIconTile": 34,
    "settingsShortcutColumns": 3,
    "taskRowMinHeight": 56,
    "taskDividerInset": 48,
    "taskScheduleToolMaxWidth": 132,
    "calendarCellMinHeight": 78,
    "calendarMonthCompactHeight": 320,
    "calendarMonthAnnotatedHeight": 380,
    "calendarMonthLargeHeight": 400,
    "calendarMonthAnnotatedLargeHeight": 460,
    "calendarYearColumns": 3,
    "calendarSwipe": 46,
    "calendarStripHeight": 52,
    "calendarStripLargeHeight": 68,
    "calendarStripGap": 6,
    "calendarExpandedRowHeight": 76,
    "calendarNowScrollLead": 120,
    "timelineHourHeight": 60,
    "timelineHourHeightLarge": 96,
    "timelineHourHeightDense": 48,
    "timelineHourHeightDenseLarge": 76,
    "timelineAllDayHeight": 76,
    "timelineAllDayHeightLarge": 120,
    "timelineDateHeaderHeight": 32,
    "timelineDateHeaderHeightLarge": 44,
    "timelineGutterWidth": 54,
    "timelineGutterWidthLarge": 70,
    "timelineWeekColumnWidth": 84,
    "timelineWeekColumnWidthLarge": 112,
    "timelineHourLabelInset": 7,
    "timelineHourLabelTopInset": 4,
    "taskDetailPeekMinHeight": 216,
    "taskDetailPeekMaxHeight": 640,
    "quickAddMaxHeight": 560,
    "boardColumnWidth": 205,
    "boardModeWidth": 148,
    "taskCheckTouch": 40,
    "taskCheckInner": 21,
    "sheetHandleWidth": 36,
    "sheetHandleHeight": 4,
  };
}
