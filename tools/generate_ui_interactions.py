#!/usr/bin/env python3
"""Generate native interaction rules and test the same Android reference cases."""
import argparse
import json
from pathlib import Path

from check_ui_actions import SOURCE_DIRS, function_body, locations, tokens

ANDROID = "app/src/main/java/com/qinghui/tasks/interaction/QhInteractionRules.kt"
HARMONY = "harmony/entry/src/main/ets/interaction/QhInteractionRules.ets"
ANDROID_TEST = "app/src/test/java/com/qinghui/tasks/interaction/QhInteractionRulesTest.kt"
HARMONY_TEST = "harmony/entry/src/test/QhInteractionRules.test.ets"


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def literal(value):
    return json.dumps(value, ensure_ascii=False)


def definitions(design):
    parity = design / "parity"
    rules = read(parity / "interaction-rules.json")
    design_tokens = read(design / "tokens.json")
    motion = design_tokens["motion"]
    task_detail_scrim = design_tokens["opacity"]["taskDetailScrim"]
    scrim_overlay = design_tokens["opacity"]["overlay"]
    scrim = rules["scrim"]["surfaces"]
    settings_shortcut_columns = design_tokens["control"]["settingsShortcutColumns"]
    pull_refresh = rules["pullRefresh"]
    spinner = rules["spinner"]
    agent_wait = rules["agentWait"]
    follow_threshold = rules["agentScroll"]["followThresholdDp"]
    detail_ratios = {
        "taskDetailReadingCap": rules["taskDetail"]["readingCap"],
        "taskDetailDraftCap": rules["taskDetail"]["draftCap"],
    }
    settings_home = rules["settings"]["home"]
    completed_modes = rules["settings"]["completedModes"]
    account_sync = rules["accountSync"]
    trash = rules["trashLifecycle"]
    if rules["version"] != 1:
        raise ValueError("未知交互规则版本")
    flags = {
        "moveSameDayEndWithStart": rules["schedule"]["moveSameDayEndWithStart"],
        "expandAdjacentDate": rules["month"]["expandAdjacentDate"],
        "keepExpansionAnchor": rules["month"]["keepExpansionAnchor"],
    }
    calendar_month = rules["calendarMonth"]
    timings = {
        "sheetMillis": motion["sheetMs"],
        "standardMillis": motion["standardMs"],
        "emphasizedMillis": motion["emphasizedMs"],
        "scrimMillis": motion["scrimMs"],
        "shortFeedbackMillis": rules["feedback"]["shortMillis"],
        "completionFeedbackMillis": rules["feedback"]["completionMillis"],
        "completionHoldMillis": rules["feedback"]["completionHoldMillis"],
        "completionTimeoutMillis": rules["feedback"]["completionTimeoutMillis"],
        "agentWaitDelayMillis": agent_wait["delayMillis"],
        "agentWaitCycleMillis": agent_wait["cycleMillis"],
        "agentWaitStepMillis": agent_wait["stepMillis"],
    }
    feedback_copy = {
        "completionBusyLabel": rules["feedback"]["completionBusyLabel"],
    }
    if not all(type(flag) is bool for flag in flags.values()):
        raise ValueError("排期与月历规则应为布尔值")
    if not all(type(value) is int and 0 < value <= 30000 for value in timings.values()):
        raise ValueError("交互动效和提示时长应在 1–30000 毫秒")
    if not all(type(value) is str and value.strip() for value in feedback_copy.values()):
        raise ValueError("完成反馈文案须为非空文本")
    if set(pull_refresh) != {"indicatorHeight", "triggerDistance", "maxDistance", "resistance"}:
        raise ValueError("下拉刷新须包含高度、触发距离、最大距离和阻尼")
    if not all(
        type(pull_refresh[key]) is int and 0 < pull_refresh[key] <= 1000
        for key in ("indicatorHeight", "triggerDistance", "maxDistance")
    ):
        raise ValueError("下拉刷新尺寸应为 1–1000")
    if not pull_refresh["indicatorHeight"] < pull_refresh["triggerDistance"] < pull_refresh["maxDistance"]:
        raise ValueError("下拉刷新高度、触发距离和最大距离必须依次增大")
    if type(pull_refresh["resistance"]) not in (int, float) or not 0 < pull_refresh["resistance"] <= 1:
        raise ValueError("下拉阻尼应为 0 到 1 的比例")
    if set(spinner) != {"diameter", "strokeWidth", "sweepDegrees", "cycleMillis"}:
        raise ValueError("加载环须包含直径、描边、扫过角度和周期")
    if not all(type(spinner[key]) is int for key in spinner):
        raise ValueError("加载环规格应为整数")
    if set(agent_wait) != {"delayMillis", "cycleMillis", "stepMillis"}:
        raise ValueError("助手等待须包含延迟、周期和步进")
    if not all(type(agent_wait[key]) is int and 0 < agent_wait[key] <= 30000 for key in agent_wait):
        raise ValueError("助手等待时长应为 1–30000 毫秒")
    if agent_wait["stepMillis"] * 3 != agent_wait["cycleMillis"]:
        raise ValueError("助手等待三点步进之和应等于周期")
    if type(follow_threshold) is not int or follow_threshold < 0:
        raise ValueError("助手列表跟随阈值须为非负整数")
    if not (
        0 < spinner["diameter"] <= 128
        and 0 < spinner["strokeWidth"] < spinner["diameter"] / 2
        and 0 < spinner["sweepDegrees"] <= 360
        and 0 < spinner["cycleMillis"] <= 30000
    ):
        raise ValueError("加载环规格超出有效范围")
    if type(task_detail_scrim) not in (int, float) or not 0 <= task_detail_scrim <= 1:
        raise ValueError("任务详情遮罩不透明度应在 0–1")
    if type(scrim_overlay) not in (int, float) or not 0 <= scrim_overlay <= 1:
        raise ValueError("模态遮罩不透明度应在 0–1")
    scrim_surfaces = {"bottomSheet", "dialog", "taskDetail", "drawer", "bottomMenu", "systemDialog"}
    if set(scrim) != scrim_surfaces:
        raise ValueError("遮罩宿主须覆盖底部面板、对话框、任务详情、侧栏、底部菜单和系统对话框")
    for surface, spec in scrim.items():
        if set(spec) != {"statusBar", "navigationBar", "alpha"}:
            raise ValueError(f"遮罩宿主 {surface} 须包含系统栏覆盖和暗度")
        if type(spec["statusBar"]) is not bool or type(spec["navigationBar"]) is not bool:
            raise ValueError(f"遮罩宿主 {surface} 的系统栏覆盖应为布尔值")
        if spec["alpha"] not in {"overlay", "taskDetail"}:
            raise ValueError(f"遮罩宿主 {surface} 的暗度须引用共享 token")
    if not all(type(value) in (int, float) and 0 < value <= 1 for value in detail_ratios.values()):
        raise ValueError("任务详情收起上限须为 0 到 1 的比例")
    if type(settings_shortcut_columns) is not int or not 1 <= settings_shortcut_columns <= 4:
        raise ValueError("设置首页快捷入口列数应为 1–4")
    if set(completed_modes) != {"show", "collapse", "hide"}:
        raise ValueError("已完成任务设置须覆盖展开、折叠和隐藏")
    for mode in completed_modes.values():
        if set(mode) != {"title", "description"} or not all(
            type(value) is str and value.strip() for value in mode.values()
        ):
            raise ValueError("已完成任务设置的标题和说明须为非空文本")
    if set(settings_home) != {"preferencesTitle", "dataTitle", "pages"}:
        raise ValueError("设置首页须包含两个分区标题和页面名称")
    if set(settings_home["pages"]) != {
        "appearance", "mainTabs", "calendarDisplay", "completedOptions", "recentlyDeletedOptions",
        "sync", "externalCalendars", "about",
    }:
        raise ValueError("设置首页页面名称须覆盖全部生产入口")
    account_sync_keys = {
        "switchEntry", "logoutEntry", "switchConfirmTitle", "switchConfirmBody",
        "switchConfirmAction", "logoutConfirmTitle", "logoutConfirmBody",
        "logoutConfirmAction", "offlineLogoutTitle", "offlineSwitchTitle",
        "offlineWarningTemplate", "offlineLogoutAction", "offlineSwitchAction",
        "offlineMessageTemplate", "offlineDefaultDetail", "logoutSuccess",
        "forcedLogoutSuccess", "offlineLogoutCancelled", "offlineSwitchCancelled",
        "offlinePendingDetail", "switchProgress", "logoutProgress",
        "forcedLogoutProgress", "forcedSwitchProgress",
    }
    if set(account_sync) != account_sync_keys:
        raise ValueError("账号同步确认文案字段不完整")
    if not all(isinstance(account_sync[key], str) and account_sync[key].strip()
               for key in account_sync_keys):
        raise ValueError("账号同步确认文案须为非空文本")
    if "{action}" not in account_sync["offlineWarningTemplate"] or \
            "{action}" not in account_sync["offlineMessageTemplate"] or \
            "{detail}" not in account_sync["offlineMessageTemplate"]:
        raise ValueError("账号风险确认模板缺少动作或原因占位符")
    if set(trash) != {
        "retentionTitle", "retentionDescription", "defaultRetentionDays", "retentionOptions",
        "deleteAction", "deleteTitle", "deleteBodyTemplate", "deletedMessageTemplate",
        "undoAction", "undoFailed", "loadingText", "emptyText", "originalMissing",
        "restoringLabel", "deletingLabel", "restoreSuccessTemplate", "restoreFailure",
        "deleteFailure", "restorePickerTitle", "readError", "retryRead", "showMore",
        "pendingSyncTemplate", "syncNow", "selectAction", "exitSelection",
        "selectedCountTemplate", "selectAll", "deselectAll", "batchDeleteTitleTemplate",
        "batchDeleteActionTemplate", "batchDeleteBody", "batchDeletedMessageTemplate", "batchDeletingLabel",
    }:
        raise ValueError("最近删除生命周期须覆盖保留时间和删除反馈")
    retention = trash["retentionOptions"]
    if len(retention) < 2 or any(
        set(option) != {"days", "label"} or type(option["days"]) is not int or option["days"] < 0 or
        not isinstance(option["label"], str) or not option["label"].strip()
        for option in retention
    ):
        raise ValueError("最近删除保留选项须包含非负天数和标签")
    retention_days = [option["days"] for option in retention]
    if len(set(retention_days)) != len(retention_days) or trash["defaultRetentionDays"] not in retention_days:
        raise ValueError("最近删除保留天数须唯一并包含默认值")
    if not all(
        isinstance(trash[key], str) and trash[key].strip()
        for key in (
            "retentionTitle", "retentionDescription", "deleteAction", "deleteTitle",
            "deleteBodyTemplate", "deletedMessageTemplate", "undoAction", "undoFailed",
            "loadingText", "emptyText", "originalMissing", "restoringLabel", "deletingLabel",
            "restoreSuccessTemplate", "restoreFailure", "deleteFailure", "restorePickerTitle",
            "readError", "retryRead", "showMore", "pendingSyncTemplate", "syncNow",
            "selectAction", "exitSelection", "selectedCountTemplate", "selectAll",
            "deselectAll", "batchDeleteTitleTemplate", "batchDeleteActionTemplate", "batchDeleteBody",
            "batchDeletedMessageTemplate", "batchDeletingLabel",
        )
    ):
        raise ValueError("最近删除生命周期文案须为非空文本")
    settings_copy = [settings_home["preferencesTitle"], settings_home["dataTitle"]] + \
        list(settings_home["pages"].values())
    if not all(type(value) is str and value.strip() for value in settings_copy):
        raise ValueError("设置首页标题须为非空文本")
    calendar_month_keys = {
        "taskLimitMin", "taskLimitMax", "taskLimitDefault", "titleChars", "barGap", "barPadding",
        "barStripe", "barCorner", "stripeCorner", "overflowBadgeWidth", "overflowBadgeAlpha",
        "titleMinFont", "titleLineFactor",
        "titleVerticalInset", "titlePreferredFont", "cellDateReserve", "cellPadding", "titleInset",
        "dotSize", "dotSpacing", "dotGap", "maxDots",
    }
    if set(calendar_month) != calendar_month_keys:
        raise ValueError("月视图显示规则字段不完整")
    if not all(type(calendar_month[key]) is int for key in ("taskLimitMin", "taskLimitMax", "taskLimitDefault")):
        raise ValueError("月视图任务数范围应为整数")
    if not 1 <= calendar_month["taskLimitMin"] < calendar_month["taskLimitMax"] <= 10:
        raise ValueError("月视图任务数范围应在 1–10 且最小值小于最大值")
    if not calendar_month["taskLimitMin"] <= calendar_month["taskLimitDefault"] <= calendar_month["taskLimitMax"]:
        raise ValueError("月视图默认任务数应位于允许范围内")
    title_chars = calendar_month["titleChars"]
    if (
        not isinstance(title_chars, list)
        or len(title_chars) != 3
        or not all(type(value) is int for value in title_chars)
        or title_chars != sorted(set(title_chars))
        or not all(1 <= value <= 32 for value in title_chars)
    ):
        raise ValueError("月视图标题字数须为三个递增且不重复的正整数")
    numeric_calendar_keys = calendar_month_keys - {
        "taskLimitMin", "taskLimitMax", "taskLimitDefault", "titleChars",
    }
    if not all(
        type(calendar_month[key]) in (int, float) and 0 < calendar_month[key] <= 100
        for key in numeric_calendar_keys
    ):
        raise ValueError("月视图任务条与标题尺寸应为 0–100")
    if not 0 < calendar_month["titleMinFont"] <= 20:
        raise ValueError("月视图标题最小字号超出有效范围")
    if not calendar_month["titleMinFont"] <= calendar_month["titlePreferredFont"] <= 100:
        raise ValueError("月视图标题基准字号须不小于最小字号")
    if type(calendar_month["maxDots"]) is not int or not 1 <= calendar_month["maxDots"] <= 9:
        raise ValueError("月视图圆点数量应为 1–9 的整数")
    detail_constants = {"taskDetailScrim": task_detail_scrim, **detail_ratios}
    visual_constants = {
        "agentScrollFollowThresholdDp": follow_threshold,
        "scrimOverlay": float(scrim_overlay),
        "pullRefreshIndicatorHeight": pull_refresh["indicatorHeight"],
        "pullRefreshTriggerDistance": pull_refresh["triggerDistance"],
        "pullRefreshMaxDistance": pull_refresh["maxDistance"],
        "pullRefreshResistance": float(pull_refresh["resistance"]),
        "spinnerDiameter": spinner["diameter"],
        "spinnerStrokeWidth": spinner["strokeWidth"],
        "spinnerSweepDegrees": spinner["sweepDegrees"],
        "spinnerCycleMillis": spinner["cycleMillis"],
        "calendarTaskLimitMin": calendar_month["taskLimitMin"],
        "calendarTaskLimitMax": calendar_month["taskLimitMax"],
        "calendarTaskLimitDefault": calendar_month["taskLimitDefault"],
        "calendarTitleCharsShort": title_chars[0],
        "calendarTitleCharsMedium": title_chars[1],
        "calendarTitleCharsLong": title_chars[2],
        "calendarTaskBarGap": float(calendar_month["barGap"]),
        "calendarTaskBarPadding": float(calendar_month["barPadding"]),
        "calendarTaskBarStripe": float(calendar_month["barStripe"]),
        "calendarTaskBarCorner": float(calendar_month["barCorner"]),
        "calendarTaskStripeCorner": float(calendar_month["stripeCorner"]),
        "calendarOverflowBadgeWidth": float(calendar_month["overflowBadgeWidth"]),
        "calendarOverflowBadgeAlpha": float(calendar_month["overflowBadgeAlpha"]),
        "calendarTaskTitleMinFont": float(calendar_month["titleMinFont"]),
        "calendarTaskTitleLineFactor": float(calendar_month["titleLineFactor"]),
        "calendarTaskTitleVerticalInset": float(calendar_month["titleVerticalInset"]),
        "calendarTaskTitlePreferredFont": float(calendar_month["titlePreferredFont"]),
        "calendarTaskCellDateReserve": float(calendar_month["cellDateReserve"]),
        "calendarTaskCellPadding": float(calendar_month["cellPadding"]),
        "calendarTaskTitleInset": float(calendar_month["titleInset"]),
        "calendarTaskDotSize": float(calendar_month["dotSize"]),
        "calendarTaskDotSpacing": float(calendar_month["dotSpacing"]),
        "calendarTaskDotGap": float(calendar_month["dotGap"]),
        "calendarTaskMaxDots": calendar_month["maxDots"],
    }
    settings_constants = {"settingsShortcutColumns": settings_shortcut_columns}
    for mode, copy in completed_modes.items():
        suffix = mode[0].upper() + mode[1:]
        settings_constants[f"settingsCompleted{suffix}Title"] = copy["title"]
        settings_constants[f"settingsCompleted{suffix}Description"] = copy["description"]
    settings_constants["settingsPreferencesTitle"] = settings_home["preferencesTitle"]
    settings_constants["settingsDataTitle"] = settings_home["dataTitle"]
    for route, label in settings_home["pages"].items():
        suffix = route[0].upper() + route[1:]
        settings_constants[f"settingsPage{suffix}Title"] = label
    settings_constants["trashRetentionTitle"] = trash["retentionTitle"]
    settings_constants["trashRetentionDescription"] = trash["retentionDescription"]
    settings_constants["trashRetentionDefaultDays"] = trash["defaultRetentionDays"]
    settings_constants["trashRetentionDays"] = retention_days
    settings_constants["trashRetentionLabels"] = [option["label"] for option in retention]
    settings_constants["trashDeleteAction"] = trash["deleteAction"]
    settings_constants["trashDeleteTitle"] = trash["deleteTitle"]
    settings_constants["trashDeleteBodyTemplate"] = trash["deleteBodyTemplate"]
    settings_constants["trashDeletedMessageTemplate"] = trash["deletedMessageTemplate"]
    settings_constants["trashUndoAction"] = trash["undoAction"]
    settings_constants["trashUndoFailed"] = trash["undoFailed"]
    settings_constants["trashLoadingText"] = trash["loadingText"]
    settings_constants["trashEmptyText"] = trash["emptyText"]
    settings_constants["trashOriginalMissing"] = trash["originalMissing"]
    settings_constants["trashRestoringLabel"] = trash["restoringLabel"]
    settings_constants["trashDeletingLabel"] = trash["deletingLabel"]
    settings_constants["trashRestoreSuccessTemplate"] = trash["restoreSuccessTemplate"]
    settings_constants["trashRestoreFailure"] = trash["restoreFailure"]
    settings_constants["trashDeleteFailure"] = trash["deleteFailure"]
    settings_constants["trashRestorePickerTitle"] = trash["restorePickerTitle"]
    settings_constants["trashReadError"] = trash["readError"]
    settings_constants["trashRetryRead"] = trash["retryRead"]
    settings_constants["trashShowMore"] = trash["showMore"]
    settings_constants["trashPendingSyncTemplate"] = trash["pendingSyncTemplate"]
    settings_constants["trashSyncNow"] = trash["syncNow"]
    settings_constants["trashSelectAction"] = trash["selectAction"]
    settings_constants["trashExitSelection"] = trash["exitSelection"]
    settings_constants["trashSelectedCountTemplate"] = trash["selectedCountTemplate"]
    settings_constants["trashSelectAll"] = trash["selectAll"]
    settings_constants["trashDeselectAll"] = trash["deselectAll"]
    settings_constants["trashBatchDeleteTitleTemplate"] = trash["batchDeleteTitleTemplate"]
    settings_constants["trashBatchDeleteActionTemplate"] = trash["batchDeleteActionTemplate"]
    settings_constants["trashBatchDeleteBody"] = trash["batchDeleteBody"]
    settings_constants["trashBatchDeletedMessageTemplate"] = trash["batchDeletedMessageTemplate"]
    settings_constants["trashBatchDeletingLabel"] = trash["batchDeletingLabel"]
    account_constants = {
        "accountSwitchEntry": account_sync["switchEntry"],
        "accountLogoutEntry": account_sync["logoutEntry"],
        "accountSwitchConfirmTitle": account_sync["switchConfirmTitle"],
        "accountSwitchConfirmBody": account_sync["switchConfirmBody"],
        "accountSwitchConfirmAction": account_sync["switchConfirmAction"],
        "accountLogoutConfirmTitle": account_sync["logoutConfirmTitle"],
        "accountLogoutConfirmBody": account_sync["logoutConfirmBody"],
        "accountLogoutConfirmAction": account_sync["logoutConfirmAction"],
        "accountOfflineLogoutTitle": account_sync["offlineLogoutTitle"],
        "accountOfflineSwitchTitle": account_sync["offlineSwitchTitle"],
        "accountOfflineWarningTemplate": account_sync["offlineWarningTemplate"],
        "accountOfflineLogoutAction": account_sync["offlineLogoutAction"],
        "accountOfflineSwitchAction": account_sync["offlineSwitchAction"],
        "accountOfflineMessageTemplate": account_sync["offlineMessageTemplate"],
        "accountOfflineDefaultDetail": account_sync["offlineDefaultDetail"],
        "accountOfflinePendingDetail": account_sync["offlinePendingDetail"],
        "accountLogoutSuccess": account_sync["logoutSuccess"],
        "accountForcedLogoutSuccess": account_sync["forcedLogoutSuccess"],
        "accountOfflineLogoutCancelled": account_sync["offlineLogoutCancelled"],
        "accountOfflineSwitchCancelled": account_sync["offlineSwitchCancelled"],
        "accountSwitchProgress": account_sync["switchProgress"],
        "accountLogoutProgress": account_sync["logoutProgress"],
        "accountForcedLogoutProgress": account_sync["forcedLogoutProgress"],
        "accountForcedSwitchProgress": account_sync["forcedSwitchProgress"],
    }
    return (
        flags,
        timings,
        feedback_copy,
        detail_constants,
        visual_constants,
        settings_constants,
        account_constants,
        scrim,
        read(parity / "interaction-cases.json"),
    )


# These decisions are emitted in both native languages. Date and time inputs are
# normalized at the platform boundary before applying the shared comparisons.
CONDITIONS = {
    "moveEnd": "(moveSameDayEndWithStart && previousStart == previousEnd) || previousEnd < nextStart",
    "rangeDate": "endDate >= startDate",
    "rangeClock": "(present(startTime) && present(endTime)",
    "clockOrder": "(endDate > startDate || endTime > startTime)",
    "toggleDay": "schedule && nextDate != currentExpandedDate",
    "weekday": "(expandAdjacentDate || month(nextDate) == visibleMonth)",
    "close": "empty(nextExpandedDate)",
    "preserveAnchor": "keepExpansionAnchor && present(currentExpandedDate) && present(currentAnchor)",
    "recurrence": "present(seriesId) && present(originalDate)",
}


def generate_rule_source(template, constants, flags, android, scrim):
    substitutions = {"constants": constants}
    for name, condition in CONDITIONS.items():
        if android:
            for argument in ("startTime", "endTime", "currentExpandedDate", "currentAnchor", "seriesId", "originalDate"):
                condition = condition.replace(f"present({argument})", f"{argument}.isNotEmpty()")
            condition = condition.replace("empty(nextExpandedDate)", "nextExpandedDate.isEmpty()")
            condition = condition.replace("month(nextDate)", "nextDate.take(7)")
        else:
            for argument in ("startTime", "endTime", "currentExpandedDate", "currentAnchor", "seriesId", "originalDate"):
                condition = condition.replace(f"present({argument})", f"{argument}.length > 0")
            condition = condition.replace("empty(nextExpandedDate)", "nextExpandedDate.length === 0")
            condition = condition.replace("month(nextDate)", "nextDate.substring(0, 7)")
            condition = condition.replace(" != ", " !== ").replace(" == ", " === ")
            for flag in flags:
                condition = condition.replace(flag, "QhInteractionRules." + flag)
        if name == "preserveAnchor":
            divider = condition.rfind(" && ") if android else condition.find(" && ")
            substitutions["anchorLine1"] = condition[:divider + 3]
            substitutions["anchorLine2"] = condition[divider + 4 :]
        else:
            substitutions[name] = condition
    for surface, spec in scrim.items():
        alpha = "taskDetailScrim" if spec["alpha"] == "taskDetail" else "scrimOverlay"
        if android:
            substitutions.setdefault("scrimAlphaBranches", []).append(
                f'        "{surface}" -> {alpha}'
            )
            substitutions.setdefault("scrimStatusBranches", []).append(
                f'        "{surface}" -> {str(spec["statusBar"]).lower()}'
            )
            substitutions.setdefault("scrimNavigationBranches", []).append(
                f'        "{surface}" -> {str(spec["navigationBar"]).lower()}'
            )
        else:
            substitutions.setdefault("scrimAlphaCases", []).append(
                f"      case '{surface}': return QhInteractionRules.{alpha};"
            )
            substitutions.setdefault("scrimStatusCases", []).append(
                f"      case '{surface}': return {str(spec['statusBar']).lower()};"
            )
            substitutions.setdefault("scrimNavigationCases", []).append(
                f"      case '{surface}': return {str(spec['navigationBar']).lower()};"
            )
    for key in ("scrimAlphaBranches", "scrimStatusBranches", "scrimNavigationBranches",
                "scrimAlphaCases", "scrimStatusCases", "scrimNavigationCases"):
        if key in substitutions:
            substitutions[key] = "\n".join(substitutions[key])
    for key, value in substitutions.items():
        template = template.replace("{" + key + "}", value)
    return template


KOTLIN = """// Generated by tools/generate_ui_interactions.py. Edit design/parity/interaction-rules.json.
package com.qinghui.tasks.interaction

internal data class CompletionTarget(val id: String, val occurrenceDate: String)

internal object QhInteractionRules {
{constants}

    // Runtime pending means queued, not consent. A committed result wins over a stale approval.
    fun agentAwaitsApproval(status: String, write: Boolean, matched: Boolean): Boolean =
        write && matched && status in setOf("pending", "waiting", "running", "sleeping", "unknown")

    fun agentFollowLatest(following: Boolean, userScrollFinished: Boolean, distanceToEndDp: Float): Boolean =
        if (userScrollFinished) distanceToEndDp <= agentScrollFollowThresholdDp else following

    fun taskDetailScrimAlpha(reveal: Float, expansion: Float): Float =
        taskDetailScrim * reveal * (1f - expansion)

    fun taskDetailCompactCap(windowHeight: Float, statusTop: Float, canExpand: Boolean): Float =
        minOf(windowHeight * (if (canExpand) taskDetailReadingCap else taskDetailDraftCap),
            (windowHeight - statusTop).coerceAtLeast(0f))

    fun scrimAlpha(surface: String): Float = when (surface) {
{scrimAlphaBranches}
        else -> scrimOverlay
    }

    fun scrimTintsStatusBar(surface: String): Boolean = when (surface) {
{scrimStatusBranches}
        else -> true
    }

    fun scrimTintsNavigationBar(surface: String): Boolean = when (surface) {
{scrimNavigationBranches}
        else -> true
    }

    fun settingsCompletedModeTitle(mode: String): String = when (mode) {
        "show" -> settingsCompletedShowTitle
        "hide" -> settingsCompletedHideTitle
        else -> settingsCompletedCollapseTitle
    }

    fun settingsCompletedModeDescription(mode: String): String = when (mode) {
        "show" -> settingsCompletedShowDescription
        "hide" -> settingsCompletedHideDescription
        else -> settingsCompletedCollapseDescription
    }

    fun settingsShortcutGridColumns(itemCount: Int): Int =
        minOf(settingsShortcutColumns, itemCount).coerceAtLeast(1)

    fun calendarMonthTaskLimit(value: Int): Int =
        value.coerceIn(calendarTaskLimitMin, calendarTaskLimitMax)

    fun calendarMonthTitleChars(value: Int): Int = when (value) {
        calendarTitleCharsShort, calendarTitleCharsMedium, calendarTitleCharsLong -> value
        else -> calendarTitleCharsLong
    }

    fun calendarMonthCellSlotCount(total: Int, maximum: Int): Int =
        if (total.coerceAtLeast(0) == 0) 0 else calendarMonthTaskLimit(maximum)

    fun calendarMonthVisibleTaskCount(total: Int, maximum: Int): Int =
        minOf(total.coerceAtLeast(0), calendarMonthTaskLimit(maximum))

    fun calendarMonthOverflowCount(total: Int, maximum: Int): Int =
        (total.coerceAtLeast(0) - calendarMonthVisibleTaskCount(total, maximum)).coerceAtLeast(0)

    fun calendarMonthShowsTaskBars(expanded: Boolean): Boolean = !expanded

    fun calendarMonthCellSlotHeight(availableHeight: Float, slotCount: Int, gap: Float): Float {
        if (availableHeight <= 0f || slotCount <= 0) return 0f
        val safeGap = gap.coerceAtLeast(0f)
        return ((availableHeight - safeGap * (slotCount - 1)) / slotCount).coerceAtLeast(1f)
    }

    fun calendarMonthTitleFontSize(
        preferredFont: Float,
        textWidth: Float,
        maxChars: Int,
        slotHeight: Float,
        minFont: Float,
    ): Float {
        val horizontal = textWidth.coerceAtLeast(1f) / maxChars.coerceAtLeast(1)
        val vertical = (slotHeight - calendarTaskTitleVerticalInset)
            .coerceAtLeast(1f) / calendarTaskTitleLineFactor
        return minOf(preferredFont, horizontal, vertical).coerceAtLeast(minFont)
    }

    fun calendarMonthEntrySortKey(completed: Boolean, time: String, title: String): String =
        (if (completed) "1" else "0") + "|" +
            (if (time.isBlank()) "00:00" else time) + "|" + title

    fun settingsHomeSectionTitle(group: String): String =
        if (group == "display") settingsPreferencesTitle else settingsDataTitle

    fun settingsHomeLabel(route: String): String = when (route) {
        "appearance" -> settingsPageAppearanceTitle
        "mainTabs" -> settingsPageMainTabsTitle
        "calendarDisplay" -> settingsPageCalendarDisplayTitle
        "completedOptions" -> settingsPageCompletedOptionsTitle
        "recentlyDeletedOptions" -> settingsPageRecentlyDeletedOptionsTitle
        "sync" -> settingsPageSyncTitle
        "externalCalendars" -> settingsPageExternalCalendarsTitle
        "about" -> settingsPageAboutTitle
        else -> route
    }

    fun trashRetentionLabel(days: Int): String {
        val index = trashRetentionDays.indexOf(days)
        val fallback = trashRetentionDays.indexOf(trashRetentionDefaultDays).coerceAtLeast(0)
        return trashRetentionLabels.getOrElse(if (index >= 0) index else fallback) { "" }
    }

    fun trashRestoreSuccess(title: String, project: String): String =
        Regex("\\\\{(title|project)\\\\}").replace(trashRestoreSuccessTemplate) {
            if (it.value == "{title}") title else project
        }

    fun completedInCurrentWeek(timestampMillis: Long, weekStartMillis: Long): Boolean =
        timestampMillis >= weekStartMillis

    fun scheduleEndAfterStart(previousStart: String, previousEnd: String, nextStart: String): String =
        if ({moveEnd}) nextStart else previousEnd

    // Callers validate or normalize dates and clocks at their own input boundary.
    fun scheduleRangeAllowed(startDate: String, startTime: String, endDate: String, endTime: String, allDay: Boolean): Boolean =
        {rangeDate} && (allDay || {rangeClock} &&
            {clockOrder}))

    fun scheduleToolLabel(startDate: String, startTime: String, endDate: String, endTime: String,
        allDay: Boolean, today: String, tomorrow: String): String {
        if (startDate.isEmpty()) return startTime
        val start = when (startDate) {
            today -> "今天"
            tomorrow -> "明天"
            else -> monthDay(startDate)
        }
        val dateLabel = if (endDate.isNotEmpty() && endDate != startDate) "$start–${monthDay(endDate)}" else start
        return when {
            allDay -> "$dateLabel, 全天"
            startTime.isBlank() -> dateLabel
            endTime.isNotBlank() -> "$dateLabel, $startTime-$endTime"
            else -> "$dateLabel, $startTime"
        }
    }

    private fun monthDay(day: String): String =
        "${day.takeLast(5).take(2).toInt()}月${day.takeLast(2).toInt()}日"

    fun expandedMonthDate(visibleMonth: String, currentExpandedDate: String, nextDate: String, schedule: Boolean): String =
        if ({toggleDay} &&
            {weekday}) nextDate else ""

    fun monthExpansionAnchor(currentAnchor: String, currentExpandedDate: String, nextExpandedDate: String): String =
        if ({close} || ({anchorLine1}
                {anchorLine2})) currentAnchor else nextExpandedDate

    fun accountIdentityChanges(
        previousEmail: String,
        previousServer: String,
        nextEmail: String,
        nextServer: String,
    ): Boolean = previousEmail.trim().isNotEmpty() &&
        (!previousEmail.trim().equals(nextEmail.trim(), ignoreCase = true) ||
            previousServer.trim().trimEnd('/') != nextServer.trim().trimEnd('/'))

    fun accountSyncRequiresRiskConfirmation(
        syncFailed: Boolean,
        conflicts: Int,
        hasUnsyncedData: Boolean,
    ): Boolean = syncFailed || conflicts > 0 || hasUnsyncedData

    fun accountOfflineWarning(action: String): String =
        accountOfflineWarningTemplate.replace("{action}", action)

    fun accountOfflineMessage(action: String, detail: String): String {
        val normalized = detail.ifBlank { accountOfflineDefaultDetail }
        return accountOfflineMessageTemplate
            .replace("{detail}", normalized)
            .replace("{action}", action)
    }

    fun completionTarget(taskId: String, seriesId: String, originalDate: String): CompletionTarget =
        if ({recurrence}) CompletionTarget(seriesId, originalDate)
        else CompletionTarget(taskId, "")
}
"""

ARKTS = """// Generated by tools/generate_ui_interactions.py. Edit design/parity/interaction-rules.json.
export class CompletionTarget {
  readonly id: string;
  readonly occurrenceDate: string;

  constructor(id: string, occurrenceDate: string) {
    this.id = id;
    this.occurrenceDate = occurrenceDate;
  }
}

export class QhInteractionRules {
{constants}

  static taskDetailScrimAlpha(reveal: number, expansion: number): number {
    return QhInteractionRules.taskDetailScrim * reveal * (1 - expansion);
  }

  static taskDetailCompactCap(windowHeight: number, statusTop: number, canExpand: boolean): number {
    const ratio = canExpand ? QhInteractionRules.taskDetailReadingCap : QhInteractionRules.taskDetailDraftCap;
    return Math.min(windowHeight * ratio, Math.max(0, windowHeight - statusTop));
  }

  static scrimAlpha(surface: string): number {
    switch (surface) {
{scrimAlphaCases}
      default: return QhInteractionRules.scrimOverlay;
    }
  }

  static scrimTintsStatusBar(surface: string): boolean {
    switch (surface) {
{scrimStatusCases}
      default: return true;
    }
  }

  static scrimTintsNavigationBar(surface: string): boolean {
    switch (surface) {
{scrimNavigationCases}
      default: return true;
    }
  }

  // Runtime pending means queued, not consent. A committed result wins over a stale approval.
  static agentAwaitsApproval(status: string, write: boolean, matched: boolean): boolean {
    return write && matched && ['pending', 'waiting', 'running', 'sleeping', 'unknown'].indexOf(status) >= 0;
  }

  static agentFollowLatest(following: boolean, userScrollFinished: boolean, distanceToEndVp: number): boolean {
    return userScrollFinished ? distanceToEndVp <= QhInteractionRules.agentScrollFollowThresholdDp : following;
  }

  static settingsCompletedModeTitle(mode: string): string {
    return mode === 'show' ? QhInteractionRules.settingsCompletedShowTitle
      : mode === 'hide' ? QhInteractionRules.settingsCompletedHideTitle
        : QhInteractionRules.settingsCompletedCollapseTitle;
  }

  static settingsCompletedModeDescription(mode: string): string {
    return mode === 'show' ? QhInteractionRules.settingsCompletedShowDescription
      : mode === 'hide' ? QhInteractionRules.settingsCompletedHideDescription
        : QhInteractionRules.settingsCompletedCollapseDescription;
  }

  static settingsShortcutGridColumns(itemCount: number): number {
    return Math.max(1, Math.min(QhInteractionRules.settingsShortcutColumns, itemCount));
  }

  static calendarMonthTaskLimit(value: number): number {
    return Math.max(
      QhInteractionRules.calendarTaskLimitMin,
      Math.min(QhInteractionRules.calendarTaskLimitMax, Math.floor(value))
    );
  }

  static calendarMonthTitleChars(value: number): number {
    const normalized = Math.floor(value);
    return normalized === QhInteractionRules.calendarTitleCharsShort ||
      normalized === QhInteractionRules.calendarTitleCharsMedium ||
      normalized === QhInteractionRules.calendarTitleCharsLong
      ? normalized
      : QhInteractionRules.calendarTitleCharsLong;
  }

  static calendarMonthCellSlotCount(total: number, maximum: number): number {
    return Math.max(0, Math.floor(total)) === 0
      ? 0
      : QhInteractionRules.calendarMonthTaskLimit(maximum);
  }

  static calendarMonthVisibleTaskCount(total: number, maximum: number): number {
    return Math.min(
      Math.max(0, Math.floor(total)),
      QhInteractionRules.calendarMonthTaskLimit(maximum)
    );
  }

  static calendarMonthOverflowCount(total: number, maximum: number): number {
    return Math.max(
      0,
      Math.floor(total) - QhInteractionRules.calendarMonthVisibleTaskCount(total, maximum)
    );
  }

  static calendarMonthShowsTaskBars(expanded: boolean): boolean {
    return !expanded;
  }

  static calendarMonthCellSlotHeight(availableHeight: number, slotCount: number, gap: number): number {
    if (availableHeight <= 0 || slotCount <= 0) {
      return 0;
    }
    const safeGap = Math.max(0, gap);
    return Math.max(1, (availableHeight - safeGap * (slotCount - 1)) / slotCount);
  }

  static calendarMonthTitleFontSize(
    preferredFont: number,
    textWidth: number,
    maxChars: number,
    slotHeight: number,
    minFont: number
  ): number {
    const horizontal = Math.max(1, textWidth) / Math.max(1, maxChars);
    const vertical = Math.max(1, slotHeight - QhInteractionRules.calendarTaskTitleVerticalInset) /
      QhInteractionRules.calendarTaskTitleLineFactor;
    return Math.max(minFont, Math.min(preferredFont, horizontal, vertical));
  }

  static calendarMonthEntrySortKey(completed: boolean, time: string, title: string): string {
    return `${completed ? '1' : '0'}|${time.trim().length === 0 ? '00:00' : time}|${title}`;
  }

  static settingsHomeSectionTitle(group: string): string {
    return group === 'display'
      ? QhInteractionRules.settingsPreferencesTitle
      : QhInteractionRules.settingsDataTitle;
  }

  static settingsHomeLabel(route: string): string {
    switch (route) {
      case 'appearance': return QhInteractionRules.settingsPageAppearanceTitle;
      case 'mainTabs': return QhInteractionRules.settingsPageMainTabsTitle;
      case 'calendarDisplay': return QhInteractionRules.settingsPageCalendarDisplayTitle;
      case 'completedOptions': return QhInteractionRules.settingsPageCompletedOptionsTitle;
      case 'recentlyDeletedOptions': return QhInteractionRules.settingsPageRecentlyDeletedOptionsTitle;
      case 'sync': return QhInteractionRules.settingsPageSyncTitle;
      case 'externalCalendars': return QhInteractionRules.settingsPageExternalCalendarsTitle;
      case 'about': return QhInteractionRules.settingsPageAboutTitle;
      default: return route;
    }
  }

  static trashRetentionLabel(days: number): string {
    const index = QhInteractionRules.trashRetentionDays.indexOf(days);
    const fallback = Math.max(0, QhInteractionRules.trashRetentionDays.indexOf(QhInteractionRules.trashRetentionDefaultDays));
    return QhInteractionRules.trashRetentionLabels[index >= 0 ? index : fallback] ?? '';
  }

  static trashRestoreSuccess(title: string, project: string): string {
    return QhInteractionRules.trashRestoreSuccessTemplate.replace(/\\{(title|project)\\}/g, (token: string) => {
      return token === '{title}' ? title : project;
    });
  }

  static completedInCurrentWeek(timestampMillis: number, weekStartMillis: number): boolean {
    return timestampMillis >= weekStartMillis;
  }

  static scheduleEndAfterStart(previousStart: string, previousEnd: string, nextStart: string): string {
    return {moveEnd}
      ? nextStart : previousEnd;
  }

  // Callers validate or normalize dates and clocks at their own input boundary.
  static scheduleRangeAllowed(startDate: string, startTime: string, endDate: string, endTime: string, allDay: boolean): boolean {
    return {rangeDate} && (allDay || {rangeClock} &&
      {clockOrder}));
  }

  static scheduleToolLabel(startDate: string, startTime: string, endDate: string, endTime: string,
    allDay: boolean, today: string, tomorrow: string): string {
    if (startDate.length === 0) { return startTime; }
    const start = startDate === today ? '今天' : startDate === tomorrow ? '明天' : QhInteractionRules.monthDay(startDate);
    const dateLabel = endDate.length > 0 && endDate !== startDate
      ? `${start}–${QhInteractionRules.monthDay(endDate)}` : start;
    if (allDay) { return `${dateLabel}, 全天`; }
    if (startTime.trim().length === 0) { return dateLabel; }
    return endTime.trim().length > 0 ? `${dateLabel}, ${startTime}-${endTime}` : `${dateLabel}, ${startTime}`;
  }

  private static monthDay(day: string): string {
    return `${Number(day.slice(-5, -3))}月${Number(day.slice(-2))}日`;
  }

  static expandedMonthDate(visibleMonth: string, currentExpandedDate: string, nextDate: string, schedule: boolean): string {
    return {toggleDay} &&
      {weekday} ? nextDate : '';
  }

  static monthExpansionAnchor(currentAnchor: string, currentExpandedDate: string, nextExpandedDate: string): string {
    return {close} || ({anchorLine1}
      {anchorLine2}) ? currentAnchor : nextExpandedDate;
  }

  static accountIdentityChanges(
    previousEmail: string,
    previousServer: string,
    nextEmail: string,
    nextServer: string
  ): boolean {
    const previousAccount = previousEmail.trim();
    if (previousAccount.length === 0) {
      return false;
    }
    const normalizeServer = (value: string): string => value.trim().replace(/\\/+$/, '');
    return previousAccount.toLowerCase() !== nextEmail.trim().toLowerCase() ||
      normalizeServer(previousServer) !== normalizeServer(nextServer);
  }

  static accountSyncRequiresRiskConfirmation(
    syncFailed: boolean,
    conflicts: number,
    hasUnsyncedData: boolean
  ): boolean {
    return syncFailed || conflicts > 0 || hasUnsyncedData;
  }

  static accountOfflineWarning(action: string): string {
    return QhInteractionRules.accountOfflineWarningTemplate.replace('{action}', action);
  }

  static accountOfflineMessage(action: string, detail: string): string {
    const normalized = detail.trim().length > 0
      ? detail : QhInteractionRules.accountOfflineDefaultDetail;
    return QhInteractionRules.accountOfflineMessageTemplate
      .replace('{detail}', normalized)
      .replace('{action}', action);
  }

  static completionTarget(taskId: string, seriesId: string, originalDate: string): CompletionTarget {
    return {recurrence}
      ? new CompletionTarget(seriesId, originalDate) : new CompletionTarget(taskId, '');
  }
}
"""


def outputs(platform, design):
    (
        flags,
        timings,
        feedback_copy,
        detail_constants,
        visual_constants,
        settings_constants,
        account_constants,
        scrim,
        cases,
    ) = definitions(design)
    functions = {
        "scheduleEndAfterStart", "scheduleRangeAllowed", "expandedMonthDate",
        "monthExpansionAnchor", "completionTarget", "taskDetailScrimAlpha", "taskDetailCompactCap", "scheduleToolLabel",
        "scrimAlpha", "scrimTintsStatusBar", "scrimTintsNavigationBar",
        "settingsCompletedModeTitle", "settingsCompletedModeDescription", "settingsShortcutGridColumns",
        "calendarMonthTaskLimit", "calendarMonthCellSlotCount", "calendarMonthTitleChars", "calendarMonthVisibleTaskCount",
        "calendarMonthOverflowCount", "calendarMonthShowsTaskBars", "calendarMonthCellSlotHeight",
        "calendarMonthTitleFontSize", "calendarMonthEntrySortKey",
        "settingsHomeLabel", "settingsHomeSectionTitle", "completedInCurrentWeek", "trashRetentionLabel",
        "trashRestoreSuccess", "accountIdentityChanges", "accountSyncRequiresRiskConfirmation",
        "accountOfflineWarning", "accountOfflineMessage", "agentFollowLatest", "agentAwaitsApproval",
    }
    if set(cases) != functions:
        raise ValueError("交互用例须覆盖全部公开决策")
    android = platform == "android"
    prefix = "// Generated by tools/generate_ui_interactions.py. Edit design/parity/interaction-cases.json.\n"
    checks = []
    for name, examples in cases.items():
        if not examples:
            raise ValueError(f"{name} 缺少用例")
        for case, args, expected in examples:
            float_result = name in {
                "taskDetailScrimAlpha", "taskDetailCompactCap", "scrimAlpha",
                "calendarMonthCellSlotHeight", "calendarMonthTitleFontSize",
            }
            float_args = {
                "agentFollowLatest": {2},
                "taskDetailScrimAlpha": {0, 1},
                "taskDetailCompactCap": {0, 1},
                "calendarMonthCellSlotHeight": {0, 2},
                "calendarMonthTitleFontSize": {0, 1, 3, 4},
            }.get(name, set())
            arguments = [
                f"{float(value)}f" if android and index in float_args else literal(value)
                for index, value in enumerate(args)
            ]
            call = f"QhInteractionRules.{name}({', '.join(arguments)})"
            expected_kotlin = literal(expected)
            if name == "completionTarget":
                expected_kotlin = f"CompletionTarget({', '.join(map(literal, expected))})"
            if android:
                if float_result:
                    checks.append(f"        assertEquals({literal(case)}, {float(expected)}f, {call}, 0.0001f)")
                else:
                    checks.append(f"        assertEquals({literal(case)}, {expected_kotlin}, {call})")
            else:
                checks.append(f"    it({literal(case)}, 0, () => {{")
                if name == "completionTarget":
                    checks.append(f"      const target = {call};")
                    checks.append(f"      expect(target.id).assertEqual({literal(expected[0])});")
                    checks.append(f"      expect(target.occurrenceDate).assertEqual({literal(expected[1])});")
                elif float_result:
                    checks.append(f"      expect(Math.abs({call} - {expected}) < 0.0001).assertTrue();")
                else:
                    checks.append(f"      expect({call}).assertEqual({literal(expected)});")
                checks.append("    });")
    if android:
        constants = "\n".join(
            [f"    private const val {key} = {literal(value)}" for key, value in flags.items()] +
            [f"    const val {key} = {value}" for key, value in timings.items()] +
            [f"    const val {key} = {literal(value)}" for key, value in feedback_copy.items()] +
            [f"    private const val {key} = {float(value)}f" for key, value in detail_constants.items()] +
            [
                f"    const val {key} = {float(value)}f"
                if type(value) is float else f"    const val {key} = {value}"
                for key, value in visual_constants.items()
            ] +
            [
                f"    val {key} = listOf({', '.join(map(literal, value))})"
                if isinstance(value, list) else
                f"    const val {key} = {value}" if type(value) is int
                else f"    const val {key} = {literal(value)}"
                for key, value in {**settings_constants, **account_constants}.items()
            ]
        )
        visual_checks = "\n".join(
            f"        assertEquals({literal(key)}, {float(value)}f, QhInteractionRules.{key}, 0.0001f)"
            if type(value) is float else
            f"        assertEquals({literal(key)}, {value}, QhInteractionRules.{key})"
            for key, value in {**timings, **visual_constants}.items()
        ) + "\n" + "\n".join(
            f"        assertEquals({literal(key)}, {literal(value)}, QhInteractionRules.{key})"
            for key, value in feedback_copy.items()
        )
        test = prefix + """package com.qinghui.tasks.interaction

import org.junit.Assert.assertEquals
import org.junit.Test

class QhInteractionRulesTest {
    @Test
    fun androidReferenceCases() {
""" + "\n".join(checks) + "\n    }\n}\n"
        test = test[:-2] + """

    @Test
    fun visualFoundationConstants() {
""" + visual_checks + """
    }
}
"""
        return {ANDROID: generate_rule_source(KOTLIN, constants, flags, android, scrim), ANDROID_TEST: test}
    constants = "\n".join(
        [f"  private static readonly {key}: boolean = {literal(value)};" for key, value in flags.items()] +
        [f"  static readonly {key}: number = {value};" for key, value in timings.items()] +
        [f"  static readonly {key}: string = {literal(value)};" for key, value in feedback_copy.items()] +
        [f"  private static readonly {key}: number = {value};" for key, value in detail_constants.items()] +
        [f"  static readonly {key}: number = {value};" for key, value in visual_constants.items()] +
        [
            f"  static readonly {key}: number[] = [{', '.join(map(literal, value))}];"
            if isinstance(value, list) and all(type(item) is int for item in value) else
            f"  static readonly {key}: string[] = [{', '.join(map(literal, value))}];"
            if isinstance(value, list) else
            f"  static readonly {key}: number = {value};" if type(value) is int
            else f"  static readonly {key}: string = {literal(value)};"
            for key, value in {**settings_constants, **account_constants}.items()
        ]
    )
    visual_checks = "\n".join(
        f"      expect(Math.abs(QhInteractionRules.{key} - {value}) < 0.0001).assertTrue();"
        if type(value) is float else
        f"      expect(QhInteractionRules.{key}).assertEqual({value});"
        for key, value in {**timings, **visual_constants}.items()
    ) + "\n" + "\n".join(
        f"      expect(QhInteractionRules.{key}).assertEqual({literal(value)});"
        for key, value in feedback_copy.items()
    )
    test = prefix + """import { describe, expect, it } from '@ohos/hypium';
import { QhInteractionRules } from '../main/ets/interaction/QhInteractionRules';

export default function interactionRulesTest() {
  describe('InteractionRules', () => {
""" + "\n".join(checks) + "\n  });\n}\n"
    test = test.replace(
        "\n  });\n}\n",
        "\n    it('visualFoundationConstants', 0, () => {\n" +
        visual_checks +
        "\n    });\n  });\n}\n",
    )
    return {HARMONY: generate_rule_source(ARKTS, constants, flags, android, scrim), HARMONY_TEST: test}


def verify(platform, root, design):
    errors = [
        f"{relative} 与共享交互规则不同。运行 tools/generate_ui_interactions.py {platform} --write"
        for relative, expected in outputs(platform, design).items()
        if not (root / relative).is_file() or (root / relative).read_text(encoding="utf-8") != expected
    ]
    rules = read(design / "parity/interaction-rules.json")
    base = root / SOURCE_DIRS[platform]
    consumer_checks = (
        (rules["consumers"][platform], True, "未接入共享决策"),
        (rules.get("forbiddenCalls", {}).get(platform, []), False, "禁止触发隐式布局动效"),
    )
    for entries, required, description in consumer_checks:
        for scope, *calls in entries:
            relative, sep, function = scope.partition("#")
            path = base / relative
            try:
                source = function_body(path, function) if sep else tokens(path.read_text(encoding="utf-8"))
                for call in calls:
                    if bool(locations(source, call)) != required:
                        errors.append(f"{scope} {description} {call}")
            except (ValueError, OSError) as error:
                errors.append(f"{scope}：{error}")
    return errors


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("platform", choices=("android", "harmony"))
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parents[1])
    parser.add_argument("--design-root", type=Path)
    parser.add_argument("--write", action="store_true")
    args = parser.parse_args()
    design = (args.design_root or args.root) / "design"
    if args.write:
        for relative, generated in outputs(args.platform, design).items():
            path = args.root / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(generated, encoding="utf-8")
        return 0
    errors = verify(args.platform, args.root, design)
    if errors:
        print("\n".join(errors))
    return int(bool(errors))


if __name__ == "__main__":
    raise SystemExit(main())
