package com.qinghui.tasks

import java.time.Instant
import java.time.ZoneId

/**
 * Pure, thread-safe formatting for the conversation history timestamp.
 *
 * Rules: a missing timestamp is "未知时间", anything within the first minute (including a
 * slightly future value from clock skew) is "刚刚", the first hour uses "N 分钟前", and older
 * values use a local calendar date. No Android Context is involved so it is JVM-testable.
 */
object AgentTimeFormat {
    private const val MINUTE_MILLIS = 60_000L
    private const val HOUR_MILLIS = 60 * MINUTE_MILLIS

    fun relative(
        updatedAt: Long,
        now: Long = System.currentTimeMillis(),
        zoneId: ZoneId = ZoneId.systemDefault(),
    ): String {
        if (updatedAt <= 0L) return "未知时间"
        val elapsed = now - updatedAt
        if (elapsed <= MINUTE_MILLIS) return "刚刚"
        if (elapsed < HOUR_MILLIS) {
            return "${elapsed / MINUTE_MILLIS} 分钟前"
        }
        val date = Instant.ofEpochMilli(updatedAt).atZone(zoneId).toLocalDate()
        return "${date.year}年${date.monthValue}月${date.dayOfMonth}日"
    }
}
