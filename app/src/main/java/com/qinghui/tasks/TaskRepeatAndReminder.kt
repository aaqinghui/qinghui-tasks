package com.qinghui.tasks

import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate

internal fun reminderTimeLabels(raw: String): List<String> = runCatching {
    val array = JSONArray(raw)
    buildList {
        for (index in 0 until array.length()) {
            when (val item = array.opt(index)) {
                is String -> if (item.isNotBlank()) add(item)
                is JSONObject -> item.optString("time", "").takeIf { it.isNotBlank() }?.let(::add)
            }
        }
    }
}.getOrDefault(emptyList())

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
        "monthlyWeekOrder", "monthlyWeekday", "endDate", "endCount", "ebbinghausPattern", "lunarDay", "lunarMonth",
    ).forEach { key -> config.remove(key) }
    when (type) {
        "weekly" -> config.put("weekDays", JSONArray().put(baseDate.dayOfWeek.value % 7))
        "monthly" -> config.put("monthDays", JSONArray().put(baseDate.dayOfMonth))
        "yearly" -> {
            config.put("months", JSONArray().put(baseDate.monthValue))
            config.put("monthDays", JSONArray().put(baseDate.dayOfMonth))
        }
    }
    return config.toString()
}

internal fun appendReminderTime(raw: String, time: String): String {
    val array = runCatching { JSONArray(raw) }.getOrElse { JSONArray() }
    if (reminderTimeLabels(raw).contains(time)) return raw
    array.put(time)
    return array.toString()
}

internal fun removeReminderTimeAt(raw: String, removeIndex: Int): String {
    val source = runCatching { JSONArray(raw) }.getOrElse { return "" }
    if (removeIndex !in 0 until source.length()) return raw
    val remaining = JSONArray()
    for (index in 0 until source.length()) {
        if (index != removeIndex) remaining.put(source.opt(index))
    }
    return if (remaining.length() == 0) "" else remaining.toString()
}
