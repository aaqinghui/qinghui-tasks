package com.qinghui.tasks.notifications

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationManagerCompat
import com.qinghui.tasks.data.Task
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter

object NotificationScheduler {
    private const val CHANNEL_ID = "qinghui_task_reminders"
    private const val MAX_ALARMS_PER_TASK = 32

    fun schedule(context: Context, task: Task) {
        cancelAlarms(context, task.id)
        if (task.completed || task.dueDate.isBlank()) return
        val times = buildList {
            if (task.dueTime.isNotBlank()) add(task.dueTime)
            addAll(parseReminderTimes(task.reminderTimesJson))
        }.distinct().take(MAX_ALARMS_PER_TASK)
        if (times.isEmpty()) return
        val date = runCatching { java.time.LocalDate.parse(task.dueDate) }.getOrNull() ?: return
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        times.forEachIndexed { index, timeValue ->
            val triggerAt = runCatching {
                val time = LocalTime.parse(timeValue, DateTimeFormatter.ofPattern("H:mm"))
                LocalDateTime.of(date, time).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
            }.getOrNull() ?: return@forEachIndexed
            if (triggerAt <= System.currentTimeMillis()) return@forEachIndexed
            val pending = pendingIntent(context, task.id, task.title, index)
            try {
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarmManager.canScheduleExactAlarms()) {
                    alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pending)
                } else {
                    alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pending)
                }
            } catch (_: SecurityException) {
                alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pending)
            }
        }
    }

    fun cancel(context: Context, taskId: String) {
        cancelAlarms(context, taskId)
        repeat(MAX_ALARMS_PER_TASK) { slot ->
            NotificationManagerCompat.from(context).cancel(notificationId(taskId, slot))
        }
    }

    private fun cancelAlarms(context: Context, taskId: String) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        alarmManager.cancel(legacyPendingIntent(context, taskId))
        repeat(MAX_ALARMS_PER_TASK) { slot -> alarmManager.cancel(pendingIntent(context, taskId, "", slot)) }
    }

    internal fun channelId(): String = CHANNEL_ID
    internal fun notificationId(taskId: String, slot: Int): Int =
        if (slot == 0) taskId.hashCode() else "$taskId#$slot".hashCode()

    private fun parseReminderTimes(raw: String): List<String> = runCatching {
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

    private fun legacyPendingIntent(context: Context, id: String): PendingIntent = pendingIntent(context, id, "", null)

    private fun pendingIntent(context: Context, id: String, title: String, slot: Int?): PendingIntent {
        val intent = Intent(context, ReminderReceiver::class.java).apply {
            putExtra(ReminderReceiver.EXTRA_TASK_ID, id)
            putExtra(ReminderReceiver.EXTRA_TITLE, title)
            putExtra(ReminderReceiver.EXTRA_REMINDER_SLOT, slot ?: 0)
        }
        val requestCode = if (slot == null) id.hashCode() else "$id#$slot".hashCode()
        return PendingIntent.getBroadcast(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}
