package com.qinghui.tasks

import com.qinghui.tasks.data.LunarCalendar
import com.qinghui.tasks.interaction.QhControlPolicy
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate

private fun reminderTime(entry: Any?): String? = when (entry) {
    is String -> entry
    is JSONObject -> entry.optString("time", "")
    else -> null
}?.takeIf(String::isNotBlank)

private fun JSONArray.reminderIndices() = (0 until length()).filter { reminderTime(opt(it)) != null }

internal fun reminderTimeLabels(raw: String): List<String> = runCatching {
    val array = JSONArray(raw)
    array.reminderIndices().mapNotNull { index ->
        reminderTime(array.opt(index))?.let { QhControlPolicy.normalizeReminderClock(it) ?: it }
    }
}.getOrDefault(emptyList())

internal fun replacePrimaryReminderTime(raw: String, time: String): String {
    val array = runCatching { JSONArray(raw) }.getOrElse { JSONArray() }
    val index = array.reminderIndices().firstOrNull() ?: return if (time.isBlank()) raw else array.put(time).toString()
    val original = array.opt(index)
    if (reminderTime(original) == time) return raw
    when {
        time.isBlank() -> array.remove(index)
        original is JSONObject -> original.put("time", time)
        else -> array.put(index, time)
    }
    return if (array.length() == 0) "" else array.toString()
}

internal fun repeatRuleLabel(raw: String): String {
    if (raw.isBlank()) return "不重复"
    val config = runCatching { JSONObject(raw) }.getOrNull() ?: return "自定义规则"
    if (!config.optBoolean("enabled", false)) return "不重复"
    val interval = config.optInt("interval", 1).coerceAtLeast(1)
    val rule = when (config.optString("type")) {
        "daily" -> if (interval == 1) "每天" else "每 $interval 天"
        "weekly" -> {
            val days = config.optJSONArray("weekDays")?.let { array ->
                (0 until array.length()).map { array.optInt(it) }.filter { it in 0..6 }.distinct().sorted()
            }.orEmpty()
            val daysText = days.joinToString("、") { listOf("周日", "周一", "周二", "周三", "周四", "周五", "周六")[it] }
            (if (interval == 1) "每周" else "每 $interval 周") + if (daysText.isBlank()) "" else " $daysText"
        }
        "monthly" -> {
            val days = config.optJSONArray("monthDays")?.let { array ->
                (0 until array.length()).map { array.optInt(it) }.filter { it in 1..31 }.distinct().sorted()
            }.orEmpty()
            (if (interval == 1) "每月" else "每 $interval 月") + if (days.isEmpty()) "" else " ${days.joinToString("、")}日"
        }
        "yearly" -> {
            val months = config.optJSONArray("months")
            val days = config.optJSONArray("monthDays")
            if (months != null && months.length() == 1 && days != null && days.length() == 1) {
                "每年 ${months.optInt(0)}月${days.optInt(0)}日"
            } else if (interval == 1) "每年" else "每 $interval 年"
        }
        "yearly_lunar" -> {
            val prefix = if (interval == 1) "每年" else "每 $interval 年"
            prefix + LunarCalendar.repeatLabel(
                config.optInt("lunarMonth", 0),
                config.optInt("lunarDay", 0),
                config.optBoolean("lunarLeap", false),
            )
        }
        else -> "其他重复规则"
    }
    val ending = when (config.optString("endType", "never")) {
        "date" -> config.optString("endDate").takeIf { it.isNotBlank() }?.let { "，至 $it" }.orEmpty()
        "count" -> config.optInt("endCount").takeIf { it > 0 }?.let { "，共 $it 次" }.orEmpty()
        else -> ""
    }
    return rule + ending
}

internal fun simpleRepeatConfig(type: String, date: String, previousJson: String): String {
    if (type.isBlank()) return ""
    val baseDate = runCatching { LocalDate.parse(date) }.getOrElse { LocalDate.now() }
    val config = runCatching { JSONObject(previousJson) }.getOrElse { JSONObject() }
        .put("enabled", true)
        .put("type", type)
        .put("interval", 1)
        .put("endType", "never")
    listOf(
        "weekDays", "monthDays", "months", "monthlyRepeatMode", "monthlyWeekRules",
        "monthlyWeekOrder", "monthlyWeekday", "endDate", "endCount", "ebbinghausPattern",
        "lunarDay", "lunarMonth", "lunarLeap",
    ).forEach { key -> config.remove(key) }
    when (type) {
        "weekly" -> config.put("weekDays", JSONArray().put(baseDate.dayOfWeek.value % 7))
        "monthly" -> config.put("monthDays", JSONArray().put(baseDate.dayOfMonth))
        "yearly" -> {
            config.put("months", JSONArray().put(baseDate.monthValue))
            config.put("monthDays", JSONArray().put(baseDate.dayOfMonth))
        }
        "yearly_lunar" -> {
            val lunar = LunarCalendar.fromSolar(baseDate)
            if (lunar != null) {
                config.put("lunarMonth", lunar.month)
                config.put("lunarDay", lunar.day)
                config.put("lunarLeap", lunar.isLeapMonth)
            } else {
                // Outside the 1900-2100 lunar table, keep the rule usable as a solar yearly one.
                config.put("type", "yearly")
                config.put("months", JSONArray().put(baseDate.monthValue))
                config.put("monthDays", JSONArray().put(baseDate.dayOfMonth))
            }
        }
    }
    return config.toString()
}

/** Keep map-based agent repeat anchors aligned with a changed task date. */
internal fun syncRepeatAnchorMap(repeat: Map<String, Any?>?, dueDate: String): Map<String, Any?>? {
    if (repeat == null || repeat["enabled"] != true) return repeat
    val date = runCatching { LocalDate.parse(dueDate) }.getOrNull() ?: return repeat
    return when (repeat["type"]) {
        "yearly" -> repeat + mapOf(
            "months" to listOf(date.monthValue),
            "monthDays" to listOf(date.dayOfMonth),
        )
        "yearly_lunar" -> {
            val lunar = LunarCalendar.fromSolar(date) ?: return repeat
            repeat + mapOf(
                "lunarMonth" to lunar.month,
                "lunarDay" to lunar.day,
                "lunarLeap" to lunar.isLeapMonth,
            )
        }
        else -> repeat
    }
}

/** Validate an agent-supplied lunar repeat against the task date. */
internal fun validateLunarRepeat(repeat: Map<String, Any?>?, dueDate: String): String? {
    if (repeat == null || repeat["enabled"] != true || repeat["type"] != "yearly_lunar") return null
    val month = (repeat["lunarMonth"] as? Number)?.toInt() ?: return "农历重复缺少月份"
    val day = (repeat["lunarDay"] as? Number)?.toInt() ?: return "农历重复缺少日期"
    if (month !in 1..12 || day !in 1..30) return "农历月份需在 1–12，日期需在 1–30"
    val leap = repeat["lunarLeap"] == true
    val base = runCatching { LocalDate.parse(dueDate) }.getOrNull() ?: return "农历重复需要任务日期"
    val lunar = LunarCalendar.fromSolar(base) ?: return "任务日期超出农历支持范围"
    if (lunar.month != month || lunar.day != day || lunar.isLeapMonth != leap) {
        return "任务日期与农历重复不一致"
    }
    return null
}

/** Keep yearly repeat anchors in step when the task date changes before saving. */
internal fun syncRepeatDateAnchor(raw: String, date: String): String {
    if (raw.isBlank()) return raw
    val config = runCatching { JSONObject(raw) }.getOrNull() ?: return raw
    if (!config.optBoolean("enabled", false)) return raw
    val baseDate = runCatching { LocalDate.parse(date) }.getOrNull() ?: return raw
    return when (config.optString("type")) {
        "yearly" -> config
            .put("months", JSONArray().put(baseDate.monthValue))
            .put("monthDays", JSONArray().put(baseDate.dayOfMonth))
            .toString()
        "yearly_lunar" -> {
            val lunar = LunarCalendar.fromSolar(baseDate) ?: return raw
            config
                .put("lunarMonth", lunar.month)
                .put("lunarDay", lunar.day)
                .put("lunarLeap", lunar.isLeapMonth)
                .toString()
        }
        else -> raw
    }
}

internal fun appendReminderTime(raw: String, time: String): String {
    if (reminderTimeLabels(raw).size >= QhControlPolicy.reminderMaxPerTask) return raw
    val array = runCatching { JSONArray(raw) }.getOrElse { JSONArray() }
    if (reminderTimeLabels(raw).contains(time)) return raw
    array.put(time)
    return array.toString()
}

internal fun removeReminderTimeAt(raw: String, removeIndex: Int): String {
    val source = runCatching { JSONArray(raw) }.getOrElse { return raw }
    val index = source.reminderIndices().getOrNull(removeIndex) ?: return raw
    source.remove(index)
    return if (source.length() == 0) "" else source.toString()
}
