package com.qinghui.tasks.flutter

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.max

data class StoredReminder(
    val id: String,
    val taskId: String,
    val taskVersion: Int,
    val triggerAtMs: Long,
    val title: String,
    val body: String,
    val dataSpaceId: String,
    val writerGeneration: Int,
)

object ReminderNative {
    private const val PREFS = "qinghui_native_reminders"
    private const val PLAN_KEY = "plan"
    private const val IDS_KEY = "scheduled_ids"
    private const val SNOOZE_KEY = "snoozes"
    const val EXTRA_ID = "reminder_id"
    const val EXTRA_TASK_ID = "task_id"
    const val EXTRA_TASK_VERSION = "task_version"
    const val EXTRA_TITLE = "title"
    const val EXTRA_BODY = "body"
    const val EXTRA_DATA_SPACE = "data_space_id"
    const val EXTRA_GENERATION = "writer_generation"
    const val ACTION_FIRE = "com.qinghui.tasks.flutter.action.REMINDER_FIRE"
    const val ACTION_COMPLETE = "com.qinghui.tasks.flutter.action.REMINDER_COMPLETE"
    const val ACTION_SNOOZE = "com.qinghui.tasks.flutter.action.REMINDER_SNOOZE"
    const val CHANNEL_ID = "qinghui_flutter_reminders_v1"
    private const val MAX_REMINDERS = 64

    @Synchronized
    fun sync(context: Context, planJson: String): String {
        val preferences = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val previousIds = preferences.getStringSet(IDS_KEY, emptySet()).orEmpty().toSet()
        val parsed = runCatching { parsePlan(planJson) }.getOrElse {
            return JSONObject()
                .put("scheduled", 0)
                .put("error", "invalid_plan")
                .toString()
        }
        val now = System.currentTimeMillis()
        val scheduled = parsed
            .filter { it.triggerAtMs > now }
            .sortedBy { it.triggerAtMs }
            .take(MAX_REMINDERS)
        val scheduledIds = scheduled.map { it.id }.toSet()
        val persisted = preferences.edit()
            .putString(PLAN_KEY, JSONArray().apply {
                scheduled.forEach { put(it.toJson()) }
            }.toString())
            .putStringSet(IDS_KEY, scheduledIds)
            .commit()
        if (!persisted) {
            return JSONObject()
                .put("scheduled", 0)
                .put("error", "persist_failed")
                .toString()
        }
        previousIds.filter { it !in scheduledIds }.forEach { id ->
            cancelAlarm(context, id)
        }
        var exact = true
        scheduled.forEach { reminder ->
            exact = schedule(context, reminder) && exact
        }
        val activeTaskIds = scheduled.map { it.taskId }.toSet()
        val snoozes = readSnoozes(context)
        val retainedSnoozes = mutableListOf<StoredReminder>()
        snoozes.forEach { snooze ->
            if (snooze.taskId in activeTaskIds && snooze.triggerAtMs > now) {
                retainedSnoozes += snooze
                exact = schedule(context, snooze) && exact
            } else {
                cancel(context, snooze.id)
            }
        }
        writeSnoozes(context, retainedSnoozes)
        return JSONObject()
            .put("scheduled", scheduled.size)
            .put("skipped", max(0, parsed.size - scheduled.size))
            .put("exact", exact)
            .toString()
    }

    @Synchronized
    fun rescheduleStored(context: Context) {
        val plan = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(PLAN_KEY, "[]")
            .orEmpty()
        sync(context, plan)
    }

    fun scheduleSnooze(context: Context, reminder: StoredReminder, minutes: Int) {
        val snooze = reminder.copy(
            id = "snooze:${reminder.taskId}:${System.currentTimeMillis()}",
            triggerAtMs = System.currentTimeMillis() + minutes * 60_000L,
            title = reminder.title,
            body = "稍后提醒",
        )
        val existing = readSnoozes(context)
            .filter { it.id != snooze.id && it.triggerAtMs > System.currentTimeMillis() }
        writeSnoozes(context, existing + snooze)
        schedule(context, snooze)
    }

    @Synchronized
    fun cancel(context: Context, id: String) {
        cancelAlarm(context, id)
        val notificationManager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        notificationManager.cancel(id.hashCode())
    }

    fun cancelAlarm(context: Context, id: String) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        alarmManager.cancel(alarmIntent(context, id, null))
    }

    @Synchronized
    fun invalidateForRecompute(context: Context) {
        val preferences = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        preferences.getStringSet(IDS_KEY, emptySet()).orEmpty().forEach { id ->
            cancelAlarm(context, id)
        }
        readSnoozes(context).forEach { cancelAlarm(context, it.id) }
        preferences.edit()
            .putString(PLAN_KEY, "[]")
            .putStringSet(IDS_KEY, emptySet())
            .putString(SNOOZE_KEY, "[]")
            .commit()
    }

    private fun readSnoozes(context: Context): List<StoredReminder> {
        val raw = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(SNOOZE_KEY, "[]").orEmpty()
        return runCatching { parsePlan(raw) }.getOrDefault(emptyList())
    }

    private fun writeSnoozes(context: Context, values: List<StoredReminder>) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit()
            .putString(SNOOZE_KEY, JSONArray().apply {
                values.forEach { put(it.toJson()) }
            }.toString())
            .commit()
    }

    fun showNotification(context: Context, reminder: StoredReminder) {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "任务提醒",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "清辉清单中的任务提醒"
            }
            manager.createNotificationChannel(channel)
        }
        val openIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val open = PendingIntent.getActivity(
            context,
            reminder.id.hashCode(),
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val complete = actionPendingIntent(context, reminder, ACTION_COMPLETE, 1)
        val snooze = actionPendingIntent(context, reminder, ACTION_SNOOZE, 2)
        val notification = Notification.Builder(context, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle(reminder.title)
            .setContentText(reminder.body)
            .setStyle(Notification.BigTextStyle().bigText(reminder.body))
            .setContentIntent(open)
            .setAutoCancel(true)
            .setCategory(Notification.CATEGORY_REMINDER)
            .addAction(Notification.Action.Builder(android.R.drawable.ic_menu_close_clear_cancel, "完成", complete).build())
            .addAction(Notification.Action.Builder(android.R.drawable.ic_lock_idle_alarm, "稍后 10 分钟", snooze).build())
            .build()
        manager.notify(reminder.id.hashCode(), notification)
    }

    private fun actionPendingIntent(
        context: Context,
        reminder: StoredReminder,
        action: String,
        salt: Int,
    ): PendingIntent {
        val intent = Intent(context, ReminderReceiver::class.java).apply {
            this.action = action
            data = Uri.parse("qinghui://reminder/${Uri.encode(reminder.id)}/$salt")
            putExtra(EXTRA_ID, reminder.id)
            putExtra(EXTRA_TASK_ID, reminder.taskId)
            putExtra(EXTRA_TASK_VERSION, reminder.taskVersion)
            putExtra(EXTRA_TITLE, reminder.title)
            putExtra(EXTRA_BODY, reminder.body)
            putExtra(EXTRA_DATA_SPACE, reminder.dataSpaceId)
            putExtra(EXTRA_GENERATION, reminder.writerGeneration)
        }
        return PendingIntent.getBroadcast(
            context,
            reminder.id.hashCode() * 31 + salt,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun schedule(context: Context, reminder: StoredReminder): Boolean {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pendingIntent = alarmIntent(context, reminder.id, reminder)
        val exact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarmManager.canScheduleExactAlarms()
        if (exact) {
            alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, reminder.triggerAtMs, pendingIntent)
        } else {
            alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, reminder.triggerAtMs, pendingIntent)
        }
        return exact
    }

    private fun alarmIntent(
        context: Context,
        id: String,
        reminder: StoredReminder?,
    ): PendingIntent {
        val intent = Intent(context, ReminderReceiver::class.java).apply {
            action = ACTION_FIRE
            data = Uri.parse("qinghui://reminder/${Uri.encode(id)}/fire")
            if (reminder != null) {
                putExtra(EXTRA_ID, reminder.id)
                putExtra(EXTRA_TASK_ID, reminder.taskId)
                putExtra(EXTRA_TASK_VERSION, reminder.taskVersion)
                putExtra(EXTRA_TITLE, reminder.title)
                putExtra(EXTRA_BODY, reminder.body)
                putExtra(EXTRA_DATA_SPACE, reminder.dataSpaceId)
                putExtra(EXTRA_GENERATION, reminder.writerGeneration)
            }
        }
        return PendingIntent.getBroadcast(
            context,
            id.hashCode(),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun parsePlan(json: String): List<StoredReminder> {
        val array = JSONArray(json)
        return (0 until array.length()).map { index ->
            val value = array.getJSONObject(index)
            StoredReminder(
                id = value.getString("id"),
                taskId = value.getString("taskId"),
                taskVersion = value.getInt("taskVersion"),
                triggerAtMs = value.getLong("triggerAtUtcMs"),
                title = value.getString("title"),
                body = value.optString("body"),
                dataSpaceId = value.optString("dataSpaceId"),
                writerGeneration = value.optInt("writerGeneration", 0),
            )
        }
    }

    private fun StoredReminder.toJson(): JSONObject = JSONObject()
        .put("id", id)
        .put("taskId", taskId)
        .put("taskVersion", taskVersion)
        .put("triggerAtUtcMs", triggerAtMs)
        .put("title", title)
        .put("body", body)
        .put("dataSpaceId", dataSpaceId)
        .put("writerGeneration", writerGeneration)
}

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val reminder = StoredReminder(
            id = intent.getStringExtra(ReminderNative.EXTRA_ID) ?: return,
            taskId = intent.getStringExtra(ReminderNative.EXTRA_TASK_ID) ?: return,
            taskVersion = intent.getIntExtra(ReminderNative.EXTRA_TASK_VERSION, 0),
            triggerAtMs = System.currentTimeMillis(),
            title = intent.getStringExtra(ReminderNative.EXTRA_TITLE) ?: "清辉清单",
            body = intent.getStringExtra(ReminderNative.EXTRA_BODY).orEmpty(),
            dataSpaceId = intent.getStringExtra(ReminderNative.EXTRA_DATA_SPACE).orEmpty(),
            writerGeneration = intent.getIntExtra(ReminderNative.EXTRA_GENERATION, 0),
        )
        when (intent.action) {
            ReminderNative.ACTION_FIRE -> ReminderNative.showNotification(context, reminder)
            ReminderNative.ACTION_COMPLETE -> {
                val commandId = NativeCommandInbox.append(
                    context,
                    "complete",
                    reminder.taskId,
                    reminder.taskVersion,
                    System.currentTimeMillis(),
                    reminder.dataSpaceId,
                    reminder.writerGeneration,
                )
                if (commandId != null) {
                    ReminderNative.cancel(context, reminder.id)
                } else {
                    openApp(context)
                }
            }
            ReminderNative.ACTION_SNOOZE -> {
                val commandId = NativeCommandInbox.append(
                    context,
                    "snooze",
                    reminder.taskId,
                    reminder.taskVersion,
                    System.currentTimeMillis(),
                    reminder.dataSpaceId,
                    reminder.writerGeneration,
                )
                if (commandId != null) {
                    ReminderNative.cancel(context, reminder.id)
                    ReminderNative.scheduleSnooze(context, reminder, 10)
                } else {
                    openApp(context)
                }
            }
        }
    }

    private fun openApp(context: Context) {
        context.startActivity(
            Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            },
        )
    }
}

class ReminderBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED -> ReminderNative.rescheduleStored(context)
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED -> ReminderNative.invalidateForRecompute(context)
        }
    }
}
