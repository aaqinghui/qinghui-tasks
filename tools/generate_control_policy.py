#!/usr/bin/env python3
"""Generate the shared control-policy constants and validation cases for both clients."""
import argparse
import json
from pathlib import Path

ANDROID = "app/src/main/java/com/qinghui/tasks/interaction/QhControlPolicy.kt"
HARMONY = "harmony/entry/src/main/ets/interaction/QhControlPolicy.ets"
ANDROID_TEST = "app/src/test/java/com/qinghui/tasks/interaction/QhControlPolicyTest.kt"
HARMONY_TEST = "harmony/entry/src/test/QhControlPolicy.test.ets"


def read(path: Path):
    return json.loads(path.read_text(encoding="utf-8"))


def literal(value):
    return json.dumps(value, ensure_ascii=False)


def require(condition, message):
    if not condition:
        raise ValueError(message)


def validate(policy):
    require(policy.get("version") == 1, "控制策略版本必须为 1")
    reminder = policy["reminder"]
    require(all(type(reminder[key]) is int and reminder[key] > 0
                for key in ("windowDays", "maxPerTask", "maxTotal", "snoozeMinutes")),
            "提醒窗口和上限必须为正整数")
    require(reminder["clockPattern"] == "HH:mm", "提醒时钟格式必须为 HH:mm")
    require(type(reminder["syncAfterComplete"]) is bool, "提醒完成后同步必须是布尔值")

    repeat = policy["repeat"]
    require(all(type(repeat[key]) is int and repeat[key] > 0
                for key in ("maxInstances", "maxScannedDays", "countMaxScannedDays", "matrixNextMaxScannedDays", "calendarLimit")),
            "重复上限必须为正整数")
    require(isinstance(repeat["types"], list) and len(set(repeat["types"])) == len(repeat["types"]),
            "重复类型必须唯一")
    require("ebbinghaus" in repeat["types"], "重复类型必须包含 ebbinghaus")
    require(isinstance(repeat["ebbinghausPattern"], list) and
            repeat["ebbinghausPattern"] == sorted(set(repeat["ebbinghausPattern"])) and
            all(type(value) is int and value > 0 for value in repeat["ebbinghausPattern"]),
            "艾宾浩斯间隔必须为递增正整数")
    require(type(repeat["ebbinghausIntervalDays"]) is int and repeat["ebbinghausIntervalDays"] > 0,
            "艾宾浩斯后续间隔必须为正整数")

    metadata = policy["defaultMetadata"]
    for key in ("categories", "projects"):
        require(isinstance(metadata[key], list) and metadata[key], f"默认{key}不能为空")
        ids = [item.get("id") for item in metadata[key]]
        require(all(isinstance(item, dict) for item in metadata[key]), f"默认{key}必须是对象")
        require(len(ids) == len(set(ids)), f"默认{key} id 必须唯一")
        for item in metadata[key]:
            require(isinstance(item.get("name"), str) and item["name"], f"默认{key}名称不能为空")
            require(isinstance(item.get("color"), str) and len(item["color"]) == 7 and
                    item["color"].startswith("#"), f"默认{key}颜色必须是 #RRGGBB")
    require(any(item["id"] == "inbox" for item in metadata["projects"]), "默认清单必须包含 inbox")

    sync = policy["sync"]
    require(type(sync["backgroundTargetMinutes"]) is int and sync["backgroundTargetMinutes"] > 0,
            "后台同步目标周期必须为正整数")
    require(set(sync["backgroundFloorMinutes"]) == {"android", "harmony"}, "后台同步下限须覆盖两端")
    require(all(type(value) is int and value > 0 for value in sync["backgroundFloorMinutes"].values()),
            "后台同步下限必须为正整数")
    require(0 < sync["foregroundThrottleSeconds"] <= 3600, "前台同步节流应为 1–3600 秒")
    require(sync["pullCheckpoint"] == "completePage", "任务拉取必须整页成功后保存进度")
    require(0 < sync["pullLimit"] <= 1000, "拉取分页应为 1–1000")
    require(0 < sync["pullMaxPages"] <= 1000, "拉取页数上限应为 1–1000")
    require(0 < sync["pushBatch"] <= 1000, "推送批量应为 1–1000")
    require(0 <= sync["maxRetries"] <= 20, "同步重试次数应为 0–20")
    require(type(sync["httpConfiguredExclusive"]) is bool, "HTTP 独占开关必须是布尔值")
    for key in ("acknowledgeOwnEcho", "ignoreStaleRevision", "conflictWhenDirtyNewer"):
        require(type(sync[key]) is bool, f"{key} 必须是布尔值")
    allowed_conflict_fields = {"title", "note", "dueDate", "deadlineDate", "priority",
                               "sortOrder", "completed", "checklist", "reminders", "tags",
                               "project", "category", "endDate", "endTime", "url", "pinned",
                               "repeat", "kanbanStatus"}
    require(isinstance(sync["conflictFields"], list) and sync["conflictFields"],
            "冲突字段不能为空")
    require(set(sync["conflictFields"]) <= allowed_conflict_fields, "冲突字段包含未知值")
    require(len(sync["conflictFields"]) == len(set(sync["conflictFields"])),
            "冲突字段必须唯一")
    require("{pull}" in sync["summaryTemplate"] and "{push}" in sync["summaryTemplate"] and
            "{conflicts}" in sync["summaryTemplate"], "同步摘要模板缺少占位符")
    require(isinstance(sync["summaryPrefix"], str) and sync["summaryPrefix"], "同步完成前缀不能为空")
    require(isinstance(sync["failurePrefix"], str) and sync["failurePrefix"], "同步失败前缀不能为空")
    require("{pull}" in sync["httpSummaryTemplate"] and "{push}" in sync["httpSummaryTemplate"] and
            "{conflicts}" in sync["httpSummaryTemplate"], "HTTP 同步摘要模板缺少占位符")
    for key in ("httpSummaryTemplateNoConflicts", "summaryTemplateNoConflicts"):
        require("{pull}" in sync[key] and "{push}" in sync[key], f"{key} 缺少占位符")
        require("{conflicts}" not in sync[key], f"{key} 不应包含冲突占位符")
    require("{reason}" in sync["failureTemplate"], "同步失败模板缺少 {reason}")

    filters = policy["filter"]
    require(isinstance(filters["allSentinel"], str) and filters["allSentinel"], "筛选全部哨兵不能为空")
    require(type(filters["excludeAbandoned"]) is bool, "排除 abandoned 必须是布尔值")
    require(filters["overdueSelection"] in {"all", "latest"}, "逾期选择只能是 all 或 latest")
    require(filters["overdueLookbackDays"] > 0 and filters["overdueMaxInstances"] > 0,
            "逾期回溯窗口和上限必须为正整数")
    require(filters["overdueRecentDays"] > 0 and filters["overdueRecentMaxInstances"] > 0,
            "近期逾期窗口和上限必须为正整数")
    require(filters["overdueRecentDays"] < filters["overdueLookbackDays"],
            "近期逾期窗口必须小于兜底回溯窗口")
    require(filters["overdueRecentMaxInstances"] <= filters["overdueMaxInstances"],
            "近期逾期上限不能超过兜底上限")
    require(isinstance(filters["overdueLabel"], str) and filters["overdueLabel"], "逾期文案不能为空")

    search = policy["search"]
    allowed_fields = {"title", "note", "url", "checklist", "tag", "status"}
    for key in ("globalFields", "viewFields"):
        require(isinstance(search[key], list) and search[key], f"{key} 不能为空")
        require(set(search[key]) <= allowed_fields, f"{key} 包含未知搜索字段")
        require(len(search[key]) == len(set(search[key])), f"{key} 字段必须唯一")
    require(type(search["excludeExternalCalendar"]) is bool, "排除外部日历必须是布尔值")
    require(type(search["tagHashPrefix"]) is bool, "标签井号前缀必须是布尔值")

    weekly = policy["weeklyReview"]
    require(type(weekly["excludeAbandoned"]) is bool, "周回顾排除 abandoned 必须是布尔值")
    require(type(weekly["sortUnfinishedByTitle"]) is bool, "周回顾标题排序必须是布尔值")
    require(type(weekly["nextWindowDays"]) is int and weekly["nextWindowDays"] > 0,
            "周回顾下周窗口必须为正整数")

    widget = policy["widget"]
    require(all(type(widget[key]) is int and widget[key] > 0
                for key in ("upcomingDays", "overdueRecentDays", "overdueRecentMaxInstances",
                            "overdueFallbackDays", "overdueFallbackMaxInstances",
                            "weekDays", "weekVisibleTasks", "weekCompactTitle")),
            "小组件参数必须为正整数")
    require(widget["overdueRecentDays"] < widget["overdueFallbackDays"],
            "小组件近期逾期窗口必须小于兜底窗口")

    state = policy["state"]
    require(type(state["restoreMainSection"]) is bool, "主分区恢复必须是布尔值")
    require(set(state["restorableSections"]) == {"tasks", "matrix", "calendar", "profile", "assistant"},
            "可恢复主分区须覆盖全部五个入口")
    require(type(state["manualGap"]) is int and state["manualGap"] > 0, "手动排序间隔必须为正整数")
    for key in ("clearTaskScopedPreferences", "reseedDefaultsAfterClear", "cancelNotificationsAfterClear"):
        require(type(state[key]) is bool, f"{key} 必须是布尔值")

    presentation = policy["presentation"]
    require(presentation["formEnterMillis"] > 0, "表单入场时长必须为正数")
    require(presentation["formEnterOffsetDp"] >= 0, "表单入场位移不能为负")
    require(presentation["weekdayOrder"] == [1, 2, 3, 4, 5, 6, 0],
            "星期顺序必须从周一开始")

    layout = policy["layout"]
    require(layout["largeFontScale"] >= 1, "大字号阈值不能小于 1")
    require(0 < layout["fontScaleMin"] <= layout["fontScaleMax"], "字号缩放范围无效")
    require(all(type(value) in (int, float) and value > 0
                for value in layout["fontScaleMultipliers"]), "字号倍率必须为正数")

    gestures = policy["gestures"]
    require(all(type(value) in (int, float) and value >= 0 for value in gestures.values()),
            "手势参数必须为非负数")

    external = policy["externalCalendar"]
    require(all(type(external[key]) is int and external[key] > 0
                for key in ("ttlMinutes", "syncWindowYears", "readPastYears", "readFutureYears",
                            "connectTimeoutSeconds", "readTimeoutSeconds", "maxWindowDays", "maxEvents", "maxCalendars")),
            "外部日历参数必须为正整数")

    agent = policy["agent"]
    require(all(type(agent[key]) is int and agent[key] > 0
                for key in ("connectTimeoutSeconds", "readTimeoutSeconds", "toolCatalogVersion",
                            "maxList", "maxListTotal", "maxBatch", "maxParentDepth",
                            "maxChecklistItems", "maxChecklistTitle", "maxKanbanStatus",
                            "promptMaxLength", "promptLabelMax")),
            "助手参数必须为正整数")
    require(agent["maxList"] <= agent["maxListTotal"], "助手单次列表上限不能超过总量上限")
    require(isinstance(agent["conflictCode"], str) and agent["conflictCode"], "助手冲突码不能为空")


def kotlin_float(value):
    return f"{float(value)}f"


def generate_kotlin(policy):
    reminder = policy["reminder"]
    repeat = policy["repeat"]
    metadata = policy["defaultMetadata"]
    sync = policy["sync"]
    filters = policy["filter"]
    search = policy["search"]
    weekly = policy["weeklyReview"]
    widget = policy["widget"]
    state = policy["state"]
    presentation = policy["presentation"]
    layout = policy["layout"]
    gestures = policy["gestures"]
    external = policy["externalCalendar"]
    agent = policy["agent"]

    categories = "\n".join(
        f'        QhDefaultCategory({literal(item["id"])}, {literal(item["name"])}, '
        f'{literal(item["color"])}, {literal(item["icon"])}),'
        for item in metadata["categories"]
    )
    projects = "\n".join(
        f'        QhDefaultProject({literal(item["id"])}, {literal(item["name"])}, '
        f'{literal(item["color"])}, {int(item["sort"])}),'
        for item in metadata["projects"]
    )
    repeat_types = ", ".join(literal(value) for value in repeat["types"])
    ebbinghaus = ", ".join(str(value) for value in repeat["ebbinghausPattern"])
    sections = ", ".join(literal(value) for value in state["restorableSections"])
    weekdays = ", ".join(str(value) for value in presentation["weekdayOrder"])
    scales = ", ".join(kotlin_float(value) for value in layout["fontScaleMultipliers"])
    global_fields = ", ".join(literal(value) for value in search["globalFields"])
    view_fields = ", ".join(literal(value) for value in search["viewFields"])
    conflict_fields = ", ".join(literal(value) for value in sync["conflictFields"])

    return f"""// Generated by tools/generate_control_policy.py. Edit design/parity/control-policy.json.
package com.qinghui.tasks.interaction

internal data class QhDefaultCategory(
    val id: String,
    val name: String,
    val color: String,
    val icon: String,
)

internal data class QhDefaultProject(
    val id: String,
    val name: String,
    val color: String,
    val sort: Int,
)

internal object QhControlPolicy {{
    const val reminderWindowDays = {reminder["windowDays"]}
    const val reminderMaxPerTask = {reminder["maxPerTask"]}
    const val reminderMaxTotal = {reminder["maxTotal"]}
    const val reminderSnoozeMinutes = {reminder["snoozeMinutes"]}
    const val reminderClockPattern = {literal(reminder["clockPattern"])}
    const val reminderSyncAfterComplete = {str(reminder["syncAfterComplete"]).lower()}

    const val repeatMaxInstances = {repeat["maxInstances"]}
    const val repeatMaxScannedDays = {repeat["maxScannedDays"]}
    const val repeatCountMaxScannedDays = {repeat["countMaxScannedDays"]}
    const val repeatMatrixNextMaxScannedDays = {repeat["matrixNextMaxScannedDays"]}
    const val repeatCalendarLimit = {repeat["calendarLimit"]}
    const val repeatEbbinghausIntervalDays = {repeat["ebbinghausIntervalDays"]}
    val repeatTypes = setOf({repeat_types})
    val repeatEbbinghausPattern = intArrayOf({ebbinghaus})

    val defaultCategories = listOf(
{categories}
    )
    val defaultProjects = listOf(
{projects}
    )

    const val syncBackgroundTargetMinutes = {sync["backgroundTargetMinutes"]}
    const val syncBackgroundFloorAndroidMinutes = {sync["backgroundFloorMinutes"]["android"]}
    const val syncBackgroundFloorHarmonyMinutes = {sync["backgroundFloorMinutes"]["harmony"]}
    const val syncForegroundThrottleSeconds = {sync["foregroundThrottleSeconds"]}
    const val syncPullLimit = {sync["pullLimit"]}
    const val syncPullMaxPages = {sync["pullMaxPages"]}
    const val syncPushBatch = {sync["pushBatch"]}
    const val syncMaxRetries = {sync["maxRetries"]}
    const val syncHttpConfiguredExclusive = {str(sync["httpConfiguredExclusive"]).lower()}
    const val syncAcknowledgeOwnEcho = {str(sync["acknowledgeOwnEcho"]).lower()}
    const val syncIgnoreStaleRevision = {str(sync["ignoreStaleRevision"]).lower()}
    const val syncConflictWhenDirtyNewer = {str(sync["conflictWhenDirtyNewer"]).lower()}
    val syncConflictFields = listOf({conflict_fields})
    const val syncSummaryTemplate = {literal(sync["summaryTemplate"])}
    const val syncSummaryTemplateNoConflicts = {literal(sync["summaryTemplateNoConflicts"])}
    const val syncHttpSummaryTemplate = {literal(sync["httpSummaryTemplate"])}
    const val syncHttpSummaryTemplateNoConflicts = {literal(sync["httpSummaryTemplateNoConflicts"])}
    const val syncSummaryPrefix = {literal(sync["summaryPrefix"])}
    const val syncFailurePrefix = {literal(sync["failurePrefix"])}
    const val syncFailureTemplate = {literal(sync["failureTemplate"])}

    const val filterAllSentinel = {literal(filters["allSentinel"])}
    const val filterExcludeAbandoned = {str(filters["excludeAbandoned"]).lower()}
    const val filterOverdueLookbackDays = {filters["overdueLookbackDays"]}
    const val filterOverdueMaxInstances = {filters["overdueMaxInstances"]}
    const val filterOverdueSelection = {literal(filters["overdueSelection"])}
    const val filterOverdueLabel = {literal(filters["overdueLabel"])}
    const val filterOverdueRecentDays = {filters["overdueRecentDays"]}
    const val filterOverdueRecentMaxInstances = {filters["overdueRecentMaxInstances"]}

    val searchGlobalFields = setOf({global_fields})
    val searchViewFields = setOf({view_fields})
    const val searchExcludeExternalCalendar = {str(search["excludeExternalCalendar"]).lower()}
    const val searchTagHashPrefix = {str(search["tagHashPrefix"]).lower()}

    const val weeklyReviewExcludeAbandoned = {str(weekly["excludeAbandoned"]).lower()}
    const val weeklyReviewSortUnfinishedByTitle = {str(weekly["sortUnfinishedByTitle"]).lower()}
    const val weeklyReviewNextWindowDays = {weekly["nextWindowDays"]}

    const val widgetUpcomingDays = {widget["upcomingDays"]}
    const val widgetOverdueRecentDays = {widget["overdueRecentDays"]}
    const val widgetOverdueRecentMaxInstances = {widget["overdueRecentMaxInstances"]}
    const val widgetOverdueFallbackDays = {widget["overdueFallbackDays"]}
    const val widgetOverdueFallbackMaxInstances = {widget["overdueFallbackMaxInstances"]}
    const val widgetWeekDays = {widget["weekDays"]}
    const val widgetWeekVisibleTasks = {widget["weekVisibleTasks"]}
    const val widgetWeekCompactTitle = {widget["weekCompactTitle"]}

    const val stateRestoreMainSection = {str(state["restoreMainSection"]).lower()}
    const val stateClearTaskScopedPreferences = {str(state["clearTaskScopedPreferences"]).lower()}
    const val stateReseedDefaultsAfterClear = {str(state["reseedDefaultsAfterClear"]).lower()}
    const val stateCancelNotificationsAfterClear = {str(state["cancelNotificationsAfterClear"]).lower()}
    val stateRestorableSections = setOf({sections})
    const val manualSortGap = {state["manualGap"]}

    const val formEnterMillis = {presentation["formEnterMillis"]}
    const val formEnterOffsetDp = {presentation["formEnterOffsetDp"]}
    val weekdayOrderMondayFirst = intArrayOf({weekdays})

    const val largeFontScale = {kotlin_float(layout["largeFontScale"])}
    const val inlineSearchWidth = {layout["inlineSearchWidth"]}
    const val fontScaleMin = {kotlin_float(layout["fontScaleMin"])}
    const val fontScaleMax = {kotlin_float(layout["fontScaleMax"])}
    val fontScaleMultipliers = listOf({scales})

    const val drawerWidth = {gestures["drawerWidth"]}
    const val drawerEdge = {gestures["drawerEdge"]}
    const val drawerSlop = {gestures["drawerSlop"]}
    const val drawerFling = {gestures["drawerFling"]}
    const val drawerClose = {gestures["drawerClose"]}
    const val drawerMaxFraction = {gestures["drawerMaxFraction"]}
    const val detailSlop = {gestures["detailSlop"]}
    const val detailFling = {gestures["detailFling"]}
    const val detailThresholdMin = {gestures["detailThresholdMin"]}
    const val detailHandle = {gestures["detailHandle"]}
    const val detailCompactHandle = {gestures["detailCompactHandle"]}
    const val calendarSwipe = {gestures["calendarSwipe"]}
    const val calendarPagerSwipe = {gestures["calendarPagerSwipe"]}
    const val calendarPan = {gestures["calendarPan"]}
    const val longPressMillis = {gestures["longPress"]}
    const val listEdge = {gestures["listEdge"]}
    const val listTickMillis = {gestures["listTick"]}
    const val listStep = {gestures["listStep"]}
    const val boardEdge = {gestures["boardEdge"]}
    const val boardTickMillis = {gestures["boardTick"]}
    const val boardStep = {gestures["boardStep"]}
    const val agendaEdge = {gestures["agendaEdge"]}
    const val agendaTickMillis = {gestures["agendaTick"]}
    const val agendaStep = {gestures["agendaStep"]}

    const val externalCalendarTtlMinutes = {external["ttlMinutes"]}
    const val externalCalendarSyncWindowYears = {external["syncWindowYears"]}
    const val externalCalendarReadPastYears = {external["readPastYears"]}
    const val externalCalendarReadFutureYears = {external["readFutureYears"]}
    const val externalCalendarConnectTimeoutSeconds = {external["connectTimeoutSeconds"]}
    const val externalCalendarReadTimeoutSeconds = {external["readTimeoutSeconds"]}
    const val externalCalendarMaxWindowDays = {external["maxWindowDays"]}
    const val externalCalendarMaxEvents = {external["maxEvents"]}
    const val externalCalendarMaxCalendars = {external["maxCalendars"]}

    const val agentConnectTimeoutSeconds = {agent["connectTimeoutSeconds"]}
    const val agentReadTimeoutSeconds = {agent["readTimeoutSeconds"]}
    val explicitMetadataTools = setOf({", ".join(literal(item) for item in agent["explicitMetadataTools"])})
    const val agentToolCatalogVersion = {agent["toolCatalogVersion"]}
    const val agentMaxList = {agent["maxList"]}
    const val agentMaxListTotal = {agent["maxListTotal"]}
    const val agentMaxBatch = {agent["maxBatch"]}
    const val agentMaxParentDepth = {agent["maxParentDepth"]}
    const val agentMaxChecklistItems = {agent["maxChecklistItems"]}
    const val agentMaxChecklistTitle = {agent["maxChecklistTitle"]}
    const val agentMaxKanbanStatus = {agent["maxKanbanStatus"]}
    const val agentPromptMaxLength = {agent["promptMaxLength"]}
    const val agentPromptLabelMax = {agent["promptLabelMax"]}
    const val agentConflictCode = {literal(agent["conflictCode"])}
    const val agentDefaultProvider = {literal(agent["defaultProvider"])}
    const val agentDefaultApi = {literal(agent["defaultApi"])}
    const val agentDefaultBaseUrl = {literal(agent["defaultBaseUrl"])}
    const val agentDefaultModel = {literal(agent["defaultModel"])}
    const val agentDefaultThinking = {literal(agent["defaultThinking"])}


    fun supportsRepeat(type: String): Boolean = type in repeatTypes

    /** Only a complete ordered page can be checkpointed. Gaps may belong to other entities. */
    fun validPullPage(since: Long, end: Long, hasMore: Boolean, revisions: List<Long>): Boolean =
        end >= since && (!hasMore || revisions.isNotEmpty()) && revisions.size <= syncPullLimit &&
            revisions.indices.all {{ i -> revisions[i] > (revisions.getOrNull(i - 1) ?: since) && revisions[i] <= end }}

    /** Pure pull decision shared by both clients. */
    fun syncPullDecision(
        localDirty: Boolean,
        localServerVersion: Long,
        localServerRevision: Long,
        localConflictVersion: Long,
        remoteVersion: Long,
        changeRevision: Long,
        remoteUpdatedBy: String,
        deviceId: String,
        localVersion: Long,
        localDeleted: Boolean = false,
        remoteDeleted: Boolean = false,
    ): String {{
        if (syncIgnoreStaleRevision && changeRevision > 0 && changeRevision <= localServerRevision) {{
            return "ignore"
        }}
        if (syncAcknowledgeOwnEcho && localDirty && remoteUpdatedBy.isNotEmpty() &&
            remoteUpdatedBy == deviceId && remoteVersion <= localVersion
        ) {{
            return "acknowledge"
        }}
        if (localDeleted && remoteDeleted && remoteVersion > localServerVersion) {{
            return "apply"
        }}
        if (syncConflictWhenDirtyNewer && (localDirty || localConflictVersion > 0) &&
            remoteVersion > localServerVersion
        ) {{
            return "conflict"
        }}
        return "apply"
    }}

    /** Accepts the legacy HarmonyOS "all" value and returns the persisted sentinel. */
    fun normalizeFilterSelection(value: String): String =
        if (value == "all") filterAllSentinel else value

    fun syncBackgroundCycleMinutes(platform: String): Int = maxOf(
        syncBackgroundTargetMinutes,
        if (platform == "harmony") syncBackgroundFloorHarmonyMinutes else syncBackgroundFloorAndroidMinutes,
    )

    /** Accepts H:mm and HH:mm, returns the HH:mm form or null. */
    fun normalizeReminderClock(value: String): String? {{
        val parts = value.trim().split(":")
        if (parts.size != 2) return null
        if (!Regex("^\\\\d{{1,2}}$").matches(parts[0]) ||
            !Regex("^\\\\d{{1,2}}$").matches(parts[1])
        ) return null
        val hour = parts[0].toIntOrNull() ?: return null
        val minute = parts[1].toIntOrNull() ?: return null
        if (hour !in 0..23 || minute !in 0..59) return null
        val hourText = if (hour < 10) "0$hour" else "$hour"
        val minuteText = if (minute < 10) "0$minute" else "$minute"
        return "$hourText:$minuteText"
    }}
}}
"""


def generate_harmony(policy):
    reminder = policy["reminder"]
    repeat = policy["repeat"]
    metadata = policy["defaultMetadata"]
    sync = policy["sync"]
    filters = policy["filter"]
    search = policy["search"]
    weekly = policy["weeklyReview"]
    widget = policy["widget"]
    state = policy["state"]
    presentation = policy["presentation"]
    layout = policy["layout"]
    gestures = policy["gestures"]
    external = policy["externalCalendar"]
    agent = policy["agent"]

    categories = "\n".join(
        f'    new QhDefaultCategory({literal(item["id"])}, {literal(item["name"])}, '
        f'{literal(item["color"])}, {literal(item["icon"])}),'
        for item in metadata["categories"]
    )
    projects = "\n".join(
        f'    new QhDefaultProject({literal(item["id"])}, {literal(item["name"])}, '
        f'{literal(item["color"])}, {int(item["sort"])}),'
        for item in metadata["projects"]
    )
    repeat_types = ", ".join(literal(value) for value in repeat["types"])
    ebbinghaus = ", ".join(str(value) for value in repeat["ebbinghausPattern"])
    sections = ", ".join(literal(value) for value in state["restorableSections"])
    weekdays = ", ".join(str(value) for value in presentation["weekdayOrder"])
    scales = ", ".join(str(float(value)) for value in layout["fontScaleMultipliers"])
    global_fields = ", ".join(literal(value) for value in search["globalFields"])
    view_fields = ", ".join(literal(value) for value in search["viewFields"])
    conflict_fields = ", ".join(literal(value) for value in sync["conflictFields"])

    return f"""// Generated by tools/generate_control_policy.py. Edit design/parity/control-policy.json.
export class QhDefaultCategory {{
  id: string;
  name: string;
  color: string;
  icon: string;

  constructor(id: string, name: string, color: string, icon: string) {{
    this.id = id;
    this.name = name;
    this.color = color;
    this.icon = icon;
  }}
}}

export class QhDefaultProject {{
  id: string;
  name: string;
  color: string;
  sort: number;

  constructor(id: string, name: string, color: string, sort: number) {{
    this.id = id;
    this.name = name;
    this.color = color;
    this.sort = sort;
  }}
}}

export class QhControlPolicy {{
  static readonly reminderWindowDays: number = {reminder["windowDays"]};
  static readonly reminderMaxPerTask: number = {reminder["maxPerTask"]};
  static readonly reminderMaxTotal: number = {reminder["maxTotal"]};
  static readonly reminderSnoozeMinutes: number = {reminder["snoozeMinutes"]};
  static readonly reminderClockPattern: string = {literal(reminder["clockPattern"])};
  static readonly reminderSyncAfterComplete: boolean = {str(reminder["syncAfterComplete"]).lower()};

  static readonly repeatMaxInstances: number = {repeat["maxInstances"]};
  static readonly repeatMaxScannedDays: number = {repeat["maxScannedDays"]};
  static readonly repeatCountMaxScannedDays: number = {repeat["countMaxScannedDays"]};
  static readonly repeatMatrixNextMaxScannedDays: number = {repeat["matrixNextMaxScannedDays"]};
  static readonly repeatCalendarLimit: number = {repeat["calendarLimit"]};
  static readonly repeatEbbinghausIntervalDays: number = {repeat["ebbinghausIntervalDays"]};
  static readonly repeatTypes: string[] = [{repeat_types}];
  static readonly repeatEbbinghausPattern: number[] = [{ebbinghaus}];

  static readonly defaultCategories: QhDefaultCategory[] = [
{categories}
  ];
  static readonly defaultProjects: QhDefaultProject[] = [
{projects}
  ];

  static readonly syncBackgroundTargetMinutes: number = {sync["backgroundTargetMinutes"]};
  static readonly syncBackgroundFloorAndroidMinutes: number = {sync["backgroundFloorMinutes"]["android"]};
  static readonly syncBackgroundFloorHarmonyMinutes: number = {sync["backgroundFloorMinutes"]["harmony"]};
  static readonly syncForegroundThrottleSeconds: number = {sync["foregroundThrottleSeconds"]};
  static readonly syncPullLimit: number = {sync["pullLimit"]};
  static readonly syncPullMaxPages: number = {sync["pullMaxPages"]};
  static readonly syncPushBatch: number = {sync["pushBatch"]};
  static readonly syncMaxRetries: number = {sync["maxRetries"]};
  static readonly syncHttpConfiguredExclusive: boolean = {str(sync["httpConfiguredExclusive"]).lower()};
  static readonly syncAcknowledgeOwnEcho: boolean = {str(sync["acknowledgeOwnEcho"]).lower()};
  static readonly syncIgnoreStaleRevision: boolean = {str(sync["ignoreStaleRevision"]).lower()};
  static readonly syncConflictWhenDirtyNewer: boolean = {str(sync["conflictWhenDirtyNewer"]).lower()};
  static readonly syncConflictFields: string[] = [{conflict_fields}];
  static readonly syncSummaryTemplate: string = {literal(sync["summaryTemplate"])};
  static readonly syncSummaryTemplateNoConflicts: string = {literal(sync["summaryTemplateNoConflicts"])};
  static readonly syncHttpSummaryTemplate: string = {literal(sync["httpSummaryTemplate"])};
  static readonly syncHttpSummaryTemplateNoConflicts: string = {literal(sync["httpSummaryTemplateNoConflicts"])};
  static readonly syncSummaryPrefix: string = {literal(sync["summaryPrefix"])};
  static readonly syncFailurePrefix: string = {literal(sync["failurePrefix"])};
  static readonly syncFailureTemplate: string = {literal(sync["failureTemplate"])};

  static readonly filterAllSentinel: string = {literal(filters["allSentinel"])};
  static readonly filterExcludeAbandoned: boolean = {str(filters["excludeAbandoned"]).lower()};
  static readonly filterOverdueLookbackDays: number = {filters["overdueLookbackDays"]};
  static readonly filterOverdueMaxInstances: number = {filters["overdueMaxInstances"]};
  static readonly filterOverdueSelection: string = {literal(filters["overdueSelection"])};
  static readonly filterOverdueLabel: string = {literal(filters["overdueLabel"])};
  static readonly filterOverdueRecentDays: number = {filters["overdueRecentDays"]};
  static readonly filterOverdueRecentMaxInstances: number = {filters["overdueRecentMaxInstances"]};

  static readonly searchGlobalFields: string[] = [{global_fields}];
  static readonly searchViewFields: string[] = [{view_fields}];
  static readonly searchExcludeExternalCalendar: boolean = {str(search["excludeExternalCalendar"]).lower()};
  static readonly searchTagHashPrefix: boolean = {str(search["tagHashPrefix"]).lower()};

  static readonly weeklyReviewExcludeAbandoned: boolean = {str(weekly["excludeAbandoned"]).lower()};
  static readonly weeklyReviewSortUnfinishedByTitle: boolean = {str(weekly["sortUnfinishedByTitle"]).lower()};
  static readonly weeklyReviewNextWindowDays: number = {weekly["nextWindowDays"]};

  static readonly widgetUpcomingDays: number = {widget["upcomingDays"]};
  static readonly widgetOverdueRecentDays: number = {widget["overdueRecentDays"]};
  static readonly widgetOverdueRecentMaxInstances: number = {widget["overdueRecentMaxInstances"]};
  static readonly widgetOverdueFallbackDays: number = {widget["overdueFallbackDays"]};
  static readonly widgetOverdueFallbackMaxInstances: number = {widget["overdueFallbackMaxInstances"]};
  static readonly widgetWeekDays: number = {widget["weekDays"]};
  static readonly widgetWeekVisibleTasks: number = {widget["weekVisibleTasks"]};
  static readonly widgetWeekCompactTitle: number = {widget["weekCompactTitle"]};

  static readonly stateRestoreMainSection: boolean = {str(state["restoreMainSection"]).lower()};
  static readonly stateClearTaskScopedPreferences: boolean = {str(state["clearTaskScopedPreferences"]).lower()};
  static readonly stateReseedDefaultsAfterClear: boolean = {str(state["reseedDefaultsAfterClear"]).lower()};
  static readonly stateCancelNotificationsAfterClear: boolean = {str(state["cancelNotificationsAfterClear"]).lower()};
  static readonly stateRestorableSections: string[] = [{sections}];
  static readonly manualSortGap: number = {state["manualGap"]};

  static readonly formEnterMillis: number = {presentation["formEnterMillis"]};
  static readonly formEnterOffsetDp: number = {presentation["formEnterOffsetDp"]};
  static readonly weekdayOrderMondayFirst: number[] = [{weekdays}];

  static readonly largeFontScale: number = {float(layout["largeFontScale"])};
  static readonly inlineSearchWidth: number = {layout["inlineSearchWidth"]};
  static readonly fontScaleMin: number = {float(layout["fontScaleMin"])};
  static readonly fontScaleMax: number = {float(layout["fontScaleMax"])};
  static readonly fontScaleMultipliers: number[] = [{scales}];

  static readonly drawerWidth: number = {gestures["drawerWidth"]};
  static readonly drawerEdge: number = {gestures["drawerEdge"]};
  static readonly drawerSlop: number = {gestures["drawerSlop"]};
  static readonly drawerFling: number = {gestures["drawerFling"]};
  static readonly drawerClose: number = {gestures["drawerClose"]};
  static readonly drawerMaxFraction: number = {gestures["drawerMaxFraction"]};
  static readonly detailSlop: number = {gestures["detailSlop"]};
  static readonly detailFling: number = {gestures["detailFling"]};
  static readonly detailThresholdMin: number = {gestures["detailThresholdMin"]};
  static readonly detailHandle: number = {gestures["detailHandle"]};
  static readonly detailCompactHandle: number = {gestures["detailCompactHandle"]};
  static readonly calendarSwipe: number = {gestures["calendarSwipe"]};
  static readonly calendarPagerSwipe: number = {gestures["calendarPagerSwipe"]};
  static readonly calendarPan: number = {gestures["calendarPan"]};
  static readonly longPressMillis: number = {gestures["longPress"]};
  static readonly listEdge: number = {gestures["listEdge"]};
  static readonly listTickMillis: number = {gestures["listTick"]};
  static readonly listStep: number = {gestures["listStep"]};
  static readonly boardEdge: number = {gestures["boardEdge"]};
  static readonly boardTickMillis: number = {gestures["boardTick"]};
  static readonly boardStep: number = {gestures["boardStep"]};
  static readonly agendaEdge: number = {gestures["agendaEdge"]};
  static readonly agendaTickMillis: number = {gestures["agendaTick"]};
  static readonly agendaStep: number = {gestures["agendaStep"]};

  static readonly externalCalendarTtlMinutes: number = {external["ttlMinutes"]};
  static readonly externalCalendarSyncWindowYears: number = {external["syncWindowYears"]};
  static readonly externalCalendarReadPastYears: number = {external["readPastYears"]};
  static readonly externalCalendarReadFutureYears: number = {external["readFutureYears"]};
  static readonly externalCalendarConnectTimeoutSeconds: number = {external["connectTimeoutSeconds"]};
  static readonly externalCalendarReadTimeoutSeconds: number = {external["readTimeoutSeconds"]};
  static readonly externalCalendarMaxWindowDays: number = {external["maxWindowDays"]};
  static readonly externalCalendarMaxEvents: number = {external["maxEvents"]};
  static readonly externalCalendarMaxCalendars: number = {external["maxCalendars"]};

  static readonly agentConnectTimeoutSeconds: number = {agent["connectTimeoutSeconds"]};
  static readonly agentReadTimeoutSeconds: number = {agent["readTimeoutSeconds"]};
  static readonly explicitMetadataTools: string[] = [{", ".join(literal(item) for item in agent["explicitMetadataTools"])}];
  static readonly agentToolCatalogVersion: number = {agent["toolCatalogVersion"]};
  static readonly agentMaxList: number = {agent["maxList"]};
  static readonly agentMaxListTotal: number = {agent["maxListTotal"]};
  static readonly agentMaxBatch: number = {agent["maxBatch"]};
  static readonly agentMaxParentDepth: number = {agent["maxParentDepth"]};
  static readonly agentMaxChecklistItems: number = {agent["maxChecklistItems"]};
  static readonly agentMaxChecklistTitle: number = {agent["maxChecklistTitle"]};
  static readonly agentMaxKanbanStatus: number = {agent["maxKanbanStatus"]};
  static readonly agentPromptMaxLength: number = {agent["promptMaxLength"]};
  static readonly agentPromptLabelMax: number = {agent["promptLabelMax"]};
  static readonly agentConflictCode: string = {literal(agent["conflictCode"])};
  static readonly agentDefaultProvider: string = {literal(agent["defaultProvider"])};
  static readonly agentDefaultApi: string = {literal(agent["defaultApi"])};
  static readonly agentDefaultBaseUrl: string = {literal(agent["defaultBaseUrl"])};
  static readonly agentDefaultModel: string = {literal(agent["defaultModel"])};
  static readonly agentDefaultThinking: string = {literal(agent["defaultThinking"])};


  static supportsRepeat(type: string): boolean {{
    return QhControlPolicy.repeatTypes.indexOf(type) >= 0;
  }}

  /** Only a complete ordered page can be checkpointed. Gaps may belong to other entities. */
  static validPullPage(since: number, end: number, hasMore: boolean, revisions: number[]): boolean {{
    return Number.isSafeInteger(end) && end >= since && (!hasMore || revisions.length > 0) &&
      revisions.length <= QhControlPolicy.syncPullLimit &&
      revisions.every((value: number, i: number) => Number.isSafeInteger(value) &&
        value > (i === 0 ? since : revisions[i - 1]) && value <= end);
  }}

  /** Pure pull decision shared by both clients. */
  static syncPullDecision(
    localDirty: boolean,
    localServerVersion: number,
    localServerRevision: number,
    localConflictVersion: number,
    remoteVersion: number,
    changeRevision: number,
    remoteUpdatedBy: string,
    deviceId: string,
    localVersion: number,
    localDeleted: boolean = false,
    remoteDeleted: boolean = false
  ): string {{
    if (QhControlPolicy.syncIgnoreStaleRevision && changeRevision > 0 &&
      changeRevision <= localServerRevision) {{
      return 'ignore';
    }}
    if (QhControlPolicy.syncAcknowledgeOwnEcho && localDirty && remoteUpdatedBy.length > 0 &&
      remoteUpdatedBy === deviceId && remoteVersion <= localVersion) {{
      return 'acknowledge';
    }}
    if (localDeleted && remoteDeleted && remoteVersion > localServerVersion) {{
      return 'apply';
    }}
    if (QhControlPolicy.syncConflictWhenDirtyNewer && (localDirty || localConflictVersion > 0) &&
      remoteVersion > localServerVersion) {{
      return 'conflict';
    }}
    return 'apply';
  }}

  /** Accepts the legacy HarmonyOS "all" value and returns the persisted sentinel. */
  static normalizeFilterSelection(value: string): string {{
    return value === 'all' ? QhControlPolicy.filterAllSentinel : value;
  }}

  static syncBackgroundCycleMinutes(platform: string): number {{
    const floor = platform === 'harmony'
      ? QhControlPolicy.syncBackgroundFloorHarmonyMinutes
      : QhControlPolicy.syncBackgroundFloorAndroidMinutes;
    return Math.max(QhControlPolicy.syncBackgroundTargetMinutes, floor);
  }}

  /** Accepts H:mm and HH:mm, returns the HH:mm form or an empty string. */
  static normalizeReminderClock(value: string): string {{
    const parts = value.trim().split(':');
    if (parts.length !== 2) {{ return ''; }}
    if (!/^\\d{{1,2}}$/.test(parts[0]) || !/^\\d{{1,2}}$/.test(parts[1])) {{ return ''; }}
    const hour = Number(parts[0]);
    const minute = Number(parts[1]);
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {{ return ''; }}
    const hourText = hour < 10 ? `0${{hour}}` : `${{hour}}`;
    const minuteText = minute < 10 ? `0${{minute}}` : `${{minute}}`;
    return `${{hourText}}:${{minuteText}}`;
  }}
}}
"""


def generate_android_test(policy):
    reminder = policy["reminder"]
    filters = policy["filter"]
    metadata = policy["defaultMetadata"]
    widget = policy["widget"]
    return f"""// Generated by tools/generate_control_policy.py. Edit design/parity/control-policy.json.
package com.qinghui.tasks.interaction

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class QhControlPolicyTest {{
    @Test
    fun sharedReminderPolicy() {{
        assertEquals({reminder["windowDays"]}, QhControlPolicy.reminderWindowDays)
        assertEquals({reminder["maxPerTask"]}, QhControlPolicy.reminderMaxPerTask)
        assertEquals({reminder["maxTotal"]}, QhControlPolicy.reminderMaxTotal)
        assertEquals("09:05", QhControlPolicy.normalizeReminderClock("09:05"))
        assertEquals("09:05", QhControlPolicy.normalizeReminderClock("9:5"))
        assertEquals("23:59", QhControlPolicy.normalizeReminderClock("23:59"))
        assertNull(QhControlPolicy.normalizeReminderClock("24:00"))
        assertNull(QhControlPolicy.normalizeReminderClock("9:60"))
        assertNull(QhControlPolicy.normalizeReminderClock("+9:05"))
        assertNull(QhControlPolicy.normalizeReminderClock("009:05"))
        assertNull(QhControlPolicy.normalizeReminderClock(""))
    }}

    @Test
    fun sharedSyncPullDecision() {{
        assertEquals(
            "ignore",
            QhControlPolicy.syncPullDecision(true, 5, 9, 0, 6, 9, "", "", 1),
        )
        assertEquals(
            "acknowledge",
            QhControlPolicy.syncPullDecision(true, 5, 4, 0, 6, 5, "device-a", "device-a", 6),
        )
        assertEquals(
            "conflict",
            QhControlPolicy.syncPullDecision(true, 5, 4, 0, 7, 5, "device-b", "device-a", 6),
        )
        assertEquals(
            "apply",
            QhControlPolicy.syncPullDecision(false, 5, 4, 0, 7, 5, "device-b", "device-a", 6),
        )
        assertEquals(
            "apply",
            QhControlPolicy.syncPullDecision(
                true, 5, 4, 0, 7, 5, "device-b", "device-a", 6,
                localDeleted = true, remoteDeleted = true,
            ),
        )
    }}

    @Test
    fun sharedRepeatPolicy() {{
        assertEquals({policy["repeat"]["maxInstances"]}, QhControlPolicy.repeatMaxInstances)
        assertTrue(QhControlPolicy.supportsRepeat("ebbinghaus"))
        assertEquals(5, QhControlPolicy.repeatEbbinghausPattern.size)
    }}

    @Test
    fun sharedFilterAndDefaults() {{
        assertEquals({literal(filters["allSentinel"])}, QhControlPolicy.filterAllSentinel)
        assertEquals({literal(filters["overdueLabel"])}, QhControlPolicy.filterOverdueLabel)
        assertEquals({len(metadata["categories"])}, QhControlPolicy.defaultCategories.size)
        assertEquals("work", QhControlPolicy.defaultCategories.first().id)
        assertEquals("inbox", QhControlPolicy.defaultProjects.first().id)
        assertEquals({filters["overdueRecentDays"]}, QhControlPolicy.filterOverdueRecentDays)
        assertTrue("title" in QhControlPolicy.searchGlobalFields)
        assertEquals({widget["weekDays"]}, QhControlPolicy.widgetWeekDays)
    }}

    @Test
    fun platformFloors() {{
        assertEquals({policy["sync"]["backgroundFloorMinutes"]["android"]}, QhControlPolicy.syncBackgroundCycleMinutes("android"))
        assertEquals({policy["sync"]["backgroundFloorMinutes"]["harmony"]}, QhControlPolicy.syncBackgroundCycleMinutes("harmony"))
    }}
}}
"""


def generate_harmony_test(policy):
    reminder = policy["reminder"]
    filters = policy["filter"]
    metadata = policy["defaultMetadata"]
    widget = policy["widget"]
    return f"""// Generated by tools/generate_control_policy.py. Edit design/parity/control-policy.json.
import {{ describe, expect, it }} from '@ohos/hypium';
import {{ QhControlPolicy }} from '../main/ets/interaction/QhControlPolicy';

export default function controlPolicyTest() {{
  describe('ControlPolicy', () => {{
    it('shares the reminder policy', 0, () => {{
      expect(QhControlPolicy.reminderWindowDays).assertEqual({reminder["windowDays"]});
      expect(QhControlPolicy.reminderMaxPerTask).assertEqual({reminder["maxPerTask"]});
      expect(QhControlPolicy.reminderMaxTotal).assertEqual({reminder["maxTotal"]});
      expect(QhControlPolicy.normalizeReminderClock('09:05')).assertEqual('09:05');
      expect(QhControlPolicy.normalizeReminderClock('9:5')).assertEqual('09:05');
      expect(QhControlPolicy.normalizeReminderClock('24:00')).assertEqual('');
      expect(QhControlPolicy.normalizeReminderClock('9:60')).assertEqual('');
      expect(QhControlPolicy.normalizeReminderClock('+9:05')).assertEqual('');
      expect(QhControlPolicy.normalizeReminderClock('009:05')).assertEqual('');
    }});

    it('shares the sync pull decision', 0, () => {{
      expect(QhControlPolicy.syncPullDecision(true, 5, 9, 0, 6, 9, '', '', 1)).assertEqual('ignore');
      expect(QhControlPolicy.syncPullDecision(true, 5, 4, 0, 6, 5, 'device-a', 'device-a', 6))
        .assertEqual('acknowledge');
      expect(QhControlPolicy.syncPullDecision(true, 5, 4, 0, 7, 5, 'device-b', 'device-a', 6))
        .assertEqual('conflict');
      expect(QhControlPolicy.syncPullDecision(false, 5, 4, 0, 7, 5, 'device-b', 'device-a', 6))
        .assertEqual('apply');
      expect(QhControlPolicy.syncPullDecision(true, 5, 4, 0, 7, 5, 'device-b', 'device-a', 6, true, true))
        .assertEqual('apply');
    }});

    it('shares the repeat policy', 0, () => {{
      expect(QhControlPolicy.repeatMaxInstances).assertEqual({policy["repeat"]["maxInstances"]});
      expect(QhControlPolicy.supportsRepeat('ebbinghaus')).assertTrue();
      expect(QhControlPolicy.repeatEbbinghausPattern.length).assertEqual(5);
    }});

    it('shares filter and default metadata', 0, () => {{
      expect(QhControlPolicy.filterAllSentinel).assertEqual({literal(filters["allSentinel"])});
      expect(QhControlPolicy.filterOverdueLabel).assertEqual({literal(filters["overdueLabel"])});
      expect(QhControlPolicy.defaultCategories.length).assertEqual({len(metadata["categories"])});
      expect(QhControlPolicy.defaultCategories[0].id).assertEqual('work');
      expect(QhControlPolicy.defaultProjects[0].id).assertEqual('inbox');
      expect(QhControlPolicy.filterOverdueRecentDays).assertEqual({filters["overdueRecentDays"]});
      expect(QhControlPolicy.searchGlobalFields.indexOf('title') >= 0).assertTrue();
      expect(QhControlPolicy.widgetWeekDays).assertEqual({widget["weekDays"]});
    }});

    it('applies platform sync floors', 0, () => {{
      expect(QhControlPolicy.syncBackgroundCycleMinutes('android'))
        .assertEqual({policy["sync"]["backgroundFloorMinutes"]["android"]});
      expect(QhControlPolicy.syncBackgroundCycleMinutes('harmony'))
        .assertEqual({policy["sync"]["backgroundFloorMinutes"]["harmony"]});
    }});
  }});
}}
"""


def outputs(policy):
    return {
        ANDROID: generate_kotlin(policy),
        HARMONY: generate_harmony(policy),
        ANDROID_TEST: generate_android_test(policy),
        HARMONY_TEST: generate_harmony_test(policy),
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", default=str(Path(__file__).resolve().parents[1]))
    parser.add_argument("--design-root")
    parser.add_argument("--write", action="store_true")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    if args.write and args.check:
        parser.error("--write and --check cannot be combined")
    root = Path(args.root).resolve()
    design_root = Path(args.design_root).resolve() if args.design_root else root
    policy = read(design_root / "design/parity/control-policy.json")
    validate(policy)
    generated = outputs(policy)
    changed = []
    for relative, content in generated.items():
        path = root / relative
        if path.exists() and path.read_text(encoding="utf-8") == content:
            continue
        changed.append(relative)
        if args.write:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content, encoding="utf-8")
    if changed:
        print("Control policy is stale: " + ", ".join(changed))
        if not args.write:
            return 1
    if args.write:
        print("Generated control policy: " + ", ".join(generated))
    else:
        print("Control policy is up to date")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
