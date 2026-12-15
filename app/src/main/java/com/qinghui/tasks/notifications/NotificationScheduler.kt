// Schedules task reminders with AlarmManager: one alarm per reminder slot, only the next future
// occurrence of a repeating task, plus snooze alarms. Exact alarms fall back to inexact when the
// OS denies SCHEDULE_EXACT_ALARM, and notification ids stay stable per task/slot so cancel and
// replace hit the same pending intent. Slot/window/snooze values come from QhControlPolicy.
// Harmony counterpart: harmony/entry/src/main/ets/reminders/ReminderService.ets.
package com.qinghui.tasks.notifications

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationManagerCompat
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.repeatOccurrences
import com.qinghui.tasks.data.supportsRepeatExpansion
import com.qinghui.tasks.interaction.QhControlPolicy
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter

object NotificationScheduler {
    private const val CHANNEL_ID = "qinghui_task_reminders_v2"
    private const val MAX_ALARMS_PER_TASK = QhControlPolicy.reminderMaxPerTask

    fun schedule(context: Context, task: Task) {
        ensureChannel(context)
        // Cancel first: an edit, completion or delete must not leave a stale alarm behind.
        // Inactive tasks also drop snoozes so a completed occurrence cannot re-alert.
        val inactive = task.completed || task.deleted || task.isAbandoned || task.scheduleDate.isBlank()
        cancelAlarms(context, task.id, includeSnooze = inactive)
        if (inactive) return
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        if (task.supportsRepeatExpansion()) {
            val today = LocalDate.now()
            val occurrences = task.repeatOccurrences(today, today.plusDays(QhControlPolicy.reminderWindowDays.toLong()))
            val slotCount = occurrences.maxOfOrNull { reminderTimes(it).size }?.coerceAtMost(MAX_ALARMS_PER_TASK) ?: 0
            repeat(slotCount) { slot ->
                // Only the next future occurrence per slot is armed; when it fires,
                // ReminderReceiver schedules the following occurrence.
                val next = nextRepeatReminder(occurrences, slot, System.currentTimeMillis()) ?: return@repeat
                scheduleAlarm(context, alarmManager, task.id, next.title, slot, next.originalDate, next.triggerAt)
            }
        } else {
            reminderTimes(task).forEachIndexed { slot, time ->
                val triggerAt = triggerAt(task.reminderDate, time) ?: return@forEachIndexed
                if (triggerAt > System.currentTimeMillis()) {
                    scheduleAlarm(context, alarmManager, task.id, task.title, slot, "", triggerAt)
                }
            }
        }
    }

    // Called after a repeat occurrence fires: arm the same slot for the next uncompleted
    // occurrence. Skipping completed/deleted instances matches projections, so a completed
    // occurrence never re-alerts.
    internal fun scheduleNextRepeatSlot(context: Context, task: Task, slot: Int) {
        if (!task.supportsRepeatExpansion() || task.completed || task.deleted || task.isAbandoned) return
        val today = LocalDate.now()
        val occurrences = task.repeatOccurrences(today, today.plusDays(QhControlPolicy.reminderWindowDays.toLong()))
        val next = nextRepeatReminder(occurrences, slot, System.currentTimeMillis()) ?: return
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        scheduleAlarm(context, alarmManager, task.id, next.title, slot, next.originalDate, next.triggerAt)
    }

    internal data class RepeatReminder(val originalDate: String, val triggerAt: Long, val title: String)

    /**
     * Moved instances can resolve later than occurrences that appear earlier in
     * the repeat list, so pick the earliest future trigger instead of the first row.
     */
    internal fun nextRepeatReminder(
        occurrences: List<Task>,
        slot: Int,
        nowMillis: Long,
    ): RepeatReminder? = occurrences.asSequence()
        .filterNot { it.completed }
        .mapNotNull { occurrence ->
            val time = reminderTimes(occurrence).getOrNull(slot) ?: return@mapNotNull null
            val triggerAt = triggerAt(occurrence.reminderDate, time) ?: return@mapNotNull null
            if (triggerAt <= nowMillis) return@mapNotNull null
            RepeatReminder(
                originalDate = occurrence.repeatInstanceDate ?: occurrence.dueDate,
                triggerAt = triggerAt,
                title = occurrence.title,
            )
        }
        .minByOrNull { it.triggerAt }

    fun cancel(context: Context, taskId: String) {
        cancelAlarms(context, taskId, includeSnooze = true)
        repeat(MAX_ALARMS_PER_TASK) { slot ->
            NotificationManagerCompat.from(context).cancel(notificationId(taskId, slot))
        }
    }

    fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val channel = NotificationChannel(
            CHANNEL_ID,
            "任务提醒",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "清辉清单的到期任务、重复任务和稍后提醒"
            enableVibration(true)
            vibrationPattern = longArrayOf(0, 220, 120, 220)
            enableLights(true)
            lightColor = 0xFF4772FA.toInt()
            setShowBadge(true)
        }
        manager.createNotificationChannel(channel)
    }

    internal fun scheduleSnooze(context: Context, taskId: String, title: String, slot: Int, occurrenceDate: String) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pending = snoozePendingIntent(context, taskId, title, slot, occurrenceDate)
        val triggerAt = System.currentTimeMillis() + QhControlPolicy.reminderSnoozeMinutes * 60 * 1000L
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

    private fun cancelAlarms(context: Context, taskId: String, includeSnooze: Boolean = false) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        alarmManager.cancel(legacyPendingIntent(context, taskId))
        repeat(MAX_ALARMS_PER_TASK) { slot ->
            alarmManager.cancel(pendingIntent(context, taskId, "", slot, ""))
            if (includeSnooze) {
                alarmManager.cancel(snoozePendingIntent(context, taskId, "", slot, ""))
            }
        }
    }

    internal fun channelId(): String = CHANNEL_ID
    internal fun notificationId(taskId: String, slot: Int): Int =
        // Slot 0 uses the bare task-id hash, the id shared with legacy alarms, so cancelling by
        // task id still finds it.
        if (slot == 0) taskId.hashCode() else "$taskId#$slot".hashCode()

    private fun reminderTimes(task: Task): List<String> =
        normalizedReminderTimes(task.scheduleTime, task.reminderTimesJson)

    private fun triggerAt(date: String, time: String): Long? = runCatching {
        val localDate = LocalDate.parse(date)
        val localTime = LocalTime.parse(time, DateTimeFormatter.ofPattern(QhControlPolicy.reminderClockPattern))
        LocalDateTime.of(localDate, localTime).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
    }.getOrNull()

    private fun scheduleAlarm(
        context: Context,
        alarmManager: AlarmManager,
        taskId: String,
        title: String,
        slot: Int,
        occurrenceDate: String,
        triggerAt: Long,
    ) {
        val pending = pendingIntent(context, taskId, title, slot, occurrenceDate)
        try {
            // SCHEDULE_EXACT_ALARM may be denied (Android 12+); fall back to an inexact alarm
            // rather than dropping the reminder.
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarmManager.canScheduleExactAlarms()) {
                alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pending)
            } else {
                alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pending)
            }
        } catch (_: SecurityException) {
            alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pending)
        }
    }

    internal fun normalizedReminderTimes(
        scheduleTime: String,
        reminderTimesJson: String,
    ): List<String> = buildList {
        // scheduleTime is the legacy single due-time reminder; it is merged with the JSON list,
        // normalized to HH:mm, deduplicated and capped by the shared policy.
        if (scheduleTime.isNotBlank()) add(scheduleTime)
        addAll(parseReminderTimes(reminderTimesJson))
    }.mapNotNull(QhControlPolicy::normalizeReminderClock)
        .distinct()
        .take(QhControlPolicy.reminderMaxPerTask)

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

    private fun legacyPendingIntent(context: Context, id: String): PendingIntent = pendingIntent(context, id, "", null, "")

    private fun pendingIntent(context: Context, id: String, title: String, slot: Int?, occurrenceDate: String): PendingIntent {
        val intent = Intent(context, ReminderReceiver::class.java).apply {
            putExtra(ReminderReceiver.EXTRA_TASK_ID, id)
            putExtra(ReminderReceiver.EXTRA_TITLE, title)
            putExtra(ReminderReceiver.EXTRA_REMINDER_SLOT, slot ?: 0)
            putExtra(ReminderReceiver.EXTRA_OCCURRENCE_DATE, occurrenceDate)
        }
        val requestCode = if (slot == null) id.hashCode() else "$id#$slot".hashCode()
        return PendingIntent.getBroadcast(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun snoozePendingIntent(context: Context, id: String, title: String, slot: Int, occurrenceDate: String): PendingIntent {
        val intent = Intent(context, ReminderReceiver::class.java).apply {
            action = ReminderReceiver.ACTION_SNOOZE_TRIGGER
            putExtra(ReminderReceiver.EXTRA_TASK_ID, id)
            putExtra(ReminderReceiver.EXTRA_TITLE, title)
            putExtra(ReminderReceiver.EXTRA_REMINDER_SLOT, slot)
            putExtra(ReminderReceiver.EXTRA_OCCURRENCE_DATE, occurrenceDate)
        }
        return PendingIntent.getBroadcast(
            context,
            "$id#snooze#$slot".hashCode(),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}
