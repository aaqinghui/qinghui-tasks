// GENERATED CODE - DO NOT MODIFY BY HAND.
// Source: design/parity/control-policy.json
// Shared client control, gesture, limit and copy policy.

abstract final class QhControlPolicy {
  static const int reminderWindowDays = 366;
  static const int reminderMaxPerTask = 32;
  static const int reminderMaxTotal = 128;
  static const int reminderSnoozeMinutes = 10;
  static const String reminderClockPattern = "HH:mm";
  static const bool reminderSyncAfterComplete = true;
  static const int repeatMaxInstances = 2000;
  static const int repeatMaxScannedDays = 3660;
  static const int repeatCountMaxScannedDays = 100000;
  static const int repeatMatrixNextMaxScannedDays = 100000;
  static const int repeatCalendarLimit = 2000;
  static const List<int> repeatEbbinghausPattern = [1, 2, 4, 7, 15];
  static const int repeatEbbinghausIntervalDays = 15;
  static const List<String> repeatTypes = [
    "daily",
    "weekly",
    "monthly",
    "yearly",
    "yearly_lunar",
    "custom",
    "ebbinghaus",
  ];
  static const List<Map<String, Object>> defaultMetadataCategories =
      <Map<String, Object>>[
        <String, Object>{
          "id": "work",
          "name": "工作",
          "color": "#E74C3C",
          "icon": "🎯",
        },
        <String, Object>{
          "id": "study",
          "name": "学习",
          "color": "#3498DB",
          "icon": "📖",
        },
        <String, Object>{
          "id": "life",
          "name": "生活",
          "color": "#27AE60",
          "icon": "☘️",
        },
      ];
  static const List<Map<String, Object>> defaultMetadataProjects =
      <Map<String, Object>>[
        <String, Object>{
          "id": "inbox",
          "name": "收集箱",
          "color": "#4772FA",
          "sort": -2147483648,
        },
      ];
  static const int syncBackgroundTargetMinutes = 15;
  static const Map<String, Object> syncBackgroundFloorMinutes =
      <String, Object>{"android": 15, "harmony": 120};
  static const int syncForegroundThrottleSeconds = 60;
  static const int syncPullLimit = 200;
  static const String syncPullCheckpoint = "completePage";
  static const int syncPullMaxPages = 50;
  static const int syncPushBatch = 200;
  static const int syncMaxRetries = 4;
  static const bool syncHttpConfiguredExclusive = true;
  static const String syncSummaryTemplate =
      "同步完成：服务器拉取 {pull}、推送 {push}；{conflicts} 个冲突待处理";
  static const String syncFailureTemplate = "同步失败：{reason}";
  static const String syncSummaryPrefix = "同步完成：";
  static const String syncHttpSummaryTemplate =
      "服务器拉取 {pull}、推送 {push}；{conflicts} 个冲突待处理";
  static const String syncFailurePrefix = "同步失败：";
  static const String syncHttpSummaryTemplateNoConflicts =
      "服务器拉取 {pull}、推送 {push}";
  static const String syncSummaryTemplateNoConflicts =
      "同步完成：服务器拉取 {pull}、推送 {push}";
  static const bool syncAcknowledgeOwnEcho = true;
  static const bool syncIgnoreStaleRevision = true;
  static const bool syncConflictWhenDirtyNewer = true;
  static const List<String> syncConflictFields = [
    "title",
    "note",
    "dueDate",
    "deadlineDate",
    "priority",
    "sortOrder",
    "completed",
    "checklist",
    "reminders",
    "tags",
    "project",
    "category",
    "endDate",
    "endTime",
    "url",
    "pinned",
    "repeat",
    "kanbanStatus",
  ];
  static const String filterAllSentinel = "全部";
  static const bool filterExcludeAbandoned = true;
  static const int filterOverdueLookbackDays = 400;
  static const int filterOverdueMaxInstances = 500;
  static const int filterOverdueRecentDays = 60;
  static const int filterOverdueRecentMaxInstances = 120;
  static const String filterOverdueSelection = "all";
  static const String filterOverdueLabel = "已过期";
  static const List<String> searchGlobalFields = [
    "title",
    "note",
    "url",
    "checklist",
    "tag",
    "status",
  ];
  static const List<String> searchViewFields = [
    "title",
    "note",
    "url",
    "checklist",
    "tag",
    "status",
  ];
  static const bool searchExcludeExternalCalendar = true;
  static const bool searchTagHashPrefix = true;
  static const bool weeklyReviewExcludeAbandoned = true;
  static const bool weeklyReviewSortUnfinishedByTitle = true;
  static const int weeklyReviewNextWindowDays = 7;
  static const int widgetUpcomingDays = 7;
  static const int widgetOverdueRecentDays = 60;
  static const int widgetOverdueRecentMaxInstances = 120;
  static const int widgetOverdueFallbackDays = 400;
  static const int widgetOverdueFallbackMaxInstances = 500;
  static const int widgetWeekDays = 5;
  static const int widgetWeekVisibleTasks = 4;
  static const int widgetWeekCompactTitle = 5;
  static const bool stateRestoreMainSection = true;
  static const List<String> stateRestorableSections = [
    "tasks",
    "matrix",
    "calendar",
    "profile",
    "assistant",
  ];
  static const int stateManualGap = 1024;
  static const bool stateClearTaskScopedPreferences = true;
  static const bool stateReseedDefaultsAfterClear = true;
  static const bool stateCancelNotificationsAfterClear = true;
  static const int presentationFormEnterMillis = 280;
  static const int presentationFormEnterOffsetDp = 24;
  static const List<int> presentationWeekdayOrder = [1, 2, 3, 4, 5, 6, 0];
  static const double layoutLargeFontScale = 1.4;
  static const int layoutInlineSearchWidth = 350;
  static const List<double> layoutFontScaleMultipliers = <double>[
    0.92,
    1.0,
    1.12,
  ];
  static const double layoutFontScaleMin = 0.5;
  static const int layoutFontScaleMax = 2;
  static const int gesturesDrawerWidth = 328;
  static const int gesturesDrawerEdge = 48;
  static const int gesturesDrawerSlop = 8;
  static const int gesturesDrawerFling = 350;
  static const int gesturesDrawerClose = 72;
  static const double gesturesDrawerMaxFraction = 0.5;
  static const int gesturesDetailSlop = 4;
  static const int gesturesDetailFling = 360;
  static const int gesturesDetailThresholdMin = 36;
  static const int gesturesDetailHandle = 32;
  static const int gesturesDetailCompactHandle = 14;
  static const int gesturesCalendarSwipe = 46;
  static const int gesturesCalendarPagerSwipe = 54;
  static const int gesturesCalendarPan = 12;
  static const int gesturesLongPress = 500;
  static const int gesturesListEdge = 56;
  static const int gesturesListTick = 32;
  static const int gesturesListStep = 16;
  static const int gesturesBoardEdge = 34;
  static const int gesturesBoardTick = 48;
  static const int gesturesBoardStep = 12;
  static const int gesturesAgendaEdge = 36;
  static const int gesturesAgendaTick = 16;
  static const int gesturesAgendaStep = 12;
  static const int externalCalendarTtlMinutes = 5;
  static const int externalCalendarSyncWindowYears = 1;
  static const int externalCalendarReadPastYears = 2;
  static const int externalCalendarReadFutureYears = 5;
  static const int externalCalendarConnectTimeoutSeconds = 20;
  static const int externalCalendarReadTimeoutSeconds = 60;
  static const int externalCalendarMaxWindowDays = 3660;
  static const int externalCalendarMaxEvents = 5000;
  static const int externalCalendarMaxCalendars = 200;
  static const int agentConnectTimeoutSeconds = 30;
  static const int agentReadTimeoutSeconds = 120;
  static const int agentToolCatalogVersion = 2;
  static const List<String> agentExplicitMetadataTools = [
    "project_update",
    "category_delete",
    "tag_delete",
    "filter_delete",
  ];
  static const int agentMaxList = 100;
  static const int agentMaxListTotal = 1000;
  static const int agentMaxBatch = 200;
  static const int agentMaxParentDepth = 32;
  static const int agentMaxChecklistItems = 100;
  static const int agentMaxChecklistTitle = 500;
  static const int agentMaxKanbanStatus = 64;
  static const int agentPromptMaxLength = 2000;
  static const int agentPromptLabelMax = 200;
  static const String agentConflictCode = "VERSION_CONFLICT";
  static const String agentDefaultProvider = "opencode-go";
  static const String agentDefaultApi = "openai-completions";
  static const String agentDefaultBaseUrl =
      "https://opencode.ai/inference/go/openai/v1";
  static const String agentDefaultModel = "deepseek-v4.1-flash";
  static const String agentDefaultThinking = "medium";
}
