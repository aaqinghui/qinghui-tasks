// Handles reminder alarms and their notification actions. Completion and snooze are performed
// here without opening the app, using goAsync for the short database write; a fired repeating
// occurrence also arms the next one for the same slot. Actions carry everything the receiver needs,
// so a redelivered alarm still works after a reboot or process death.
// Harmony counterpart: harmony/entry/src/main/ets/reminders/ReminderService.ets.
package com.qinghui.tasks.notifications

import android.Manifest
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import com.qinghui.tasks.MainActivity
import com.qinghui.tasks.R
import com.qinghui.tasks.data.TaskDatabase
import com.qinghui.tasks.data.TaskWorkspace
import com.qinghui.tasks.data.WorkspaceChangedException
import com.qinghui.tasks.data.supportsRepeatExpansion
import com.qinghui.tasks.interaction.QhControlPolicy
import com.qinghui.tasks.sync.SyncWorkScheduler
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val taskId = intent.getStringExtra(EXTRA_TASK_ID).orEmpty()
        val title = intent.getStringExtra(EXTRA_TITLE).orEmpty().ifBlank { "任务提醒" }
        val slot = intent.getIntExtra(EXTRA_REMINDER_SLOT, 0)
        val occurrenceDate = intent.getStringExtra(EXTRA_OCCURRENCE_DATE).orEmpty()
        when (intent.action) {
            ACTION_COMPLETE -> {
                completeTask(context, taskId, occurrenceDate)
                return
            }
            ACTION_SNOOZE -> {
                NotificationScheduler.scheduleSnooze(context, taskId, title, slot, occurrenceDate)
                NotificationManagerCompat.from(context).cancel(NotificationScheduler.notificationId(taskId, slot))
                return
            }
        }

        if (taskId.isNotBlank() && occurrenceDate.isNotBlank() && intent.action != ACTION_SNOOZE_TRIGGER) {
            // A muted or revoked notification must not break the one-alarm-per-slot chain.
            armNextRepeat(context, taskId, slot)
        }
        // Permission and channel availability govern the notification, not the alarm chain.
        if (Build.VERSION.SDK_INT >= 33 &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) return

        NotificationScheduler.ensureChannel(context)
        val openApp = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(MainActivity.EXTRA_OPEN_TASK_ID, taskId)
            putExtra(MainActivity.EXTRA_OPEN_INSTANCE_DATE, occurrenceDate)
        }
        val contentIntent = android.app.PendingIntent.getActivity(
            context,
            "$taskId#$slot#$occurrenceDate#open".hashCode(),
            openApp,
            android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE,
        )
        val completeIntent = actionPendingIntent(context, ACTION_COMPLETE, taskId, title, slot, occurrenceDate)
        val snoozeIntent = actionPendingIntent(context, ACTION_SNOOZE, taskId, title, slot, occurrenceDate)
        val notification = NotificationCompat.Builder(context, NotificationScheduler.channelId())
            .setSmallIcon(R.drawable.ic_notification_qinghui)
            .setContentTitle(title)
            .setContentText("任务提醒")
            .setContentIntent(contentIntent)
            .addAction(
                NotificationCompat.Action.Builder(android.R.drawable.checkbox_on_background, "完成", completeIntent).build(),
            )
            .addAction(
                NotificationCompat.Action.Builder(android.R.drawable.ic_popup_reminder, "稍后 10 分钟", snoozeIntent).build(),
            )
            .setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setGroup("qinghui_task_reminders")
            .setColor(0xFF4772FA.toInt())
            .setShowWhen(true)
            .setOnlyAlertOnce(false)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .build()
        try {
            NotificationManagerCompat.from(context).notify(NotificationScheduler.notificationId(taskId, slot), notification)
        } catch (_: SecurityException) {
            // The user can revoke notifications between the permission check and notify().
        }
    }

    private fun armNextRepeat(context: Context, taskId: String, slot: Int) {
        val generation = TaskWorkspace.generation.value
        val pending = goAsync()
        CoroutineScope(SupervisorJob() + Dispatchers.IO).launch {
            try {
                TaskWorkspace.edit(generation) {
                    TaskDatabase(context).use { database ->
                        val task = database.byId(taskId) ?: return@use
                        NotificationScheduler.scheduleNextRepeatSlot(context, task, slot)
                    }
                }
            } catch (_: WorkspaceChangedException) {
                // An alarm from a signed-out workspace must not be scheduled again.
            } catch (error: Exception) {
                Log.w("QinghuiReminder", "Could not schedule next repeat", error)
            } finally {
                pending.finish()
            }
        }
    }

    private fun completeTask(context: Context, taskId: String, occurrenceDate: String) {
        if (taskId.isBlank()) return
        val pending = goAsync()
        CoroutineScope(SupervisorJob() + Dispatchers.IO).launch {
            try {
                TaskDatabase(context).use { database ->
                    val task = database.byId(taskId) ?: return@use
                    // With an occurrence date the action completes only that repeat instance;
                    // without one it completes the whole task.
                    val updated = if (occurrenceDate.isNotBlank() && task.supportsRepeatExpansion()) {
                        task.withRepeatInstanceCompletion(occurrenceDate, true)
                    } else {
                        task.withCompletion(true)
                    }
                    database.save(updated)
                    NotificationScheduler.cancel(context, taskId)
                    if (!updated.completed) NotificationScheduler.schedule(context, updated)
                }
                context.sendBroadcast(Intent(MainActivity.ACTION_TASKS_CHANGED).setPackage(context.packageName))
                if (QhControlPolicy.reminderSyncAfterComplete) {
                    SyncWorkScheduler.requestImmediateSync(context)
                }
            } finally {
                pending.finish()
            }
        }
    }

    private fun actionPendingIntent(
        context: Context,
        action: String,
        taskId: String,
        title: String,
        slot: Int,
        occurrenceDate: String,
    ): android.app.PendingIntent {
        val intent = Intent(context, ReminderReceiver::class.java).apply {
            this.action = action
            putExtra(EXTRA_TASK_ID, taskId)
            putExtra(EXTRA_TITLE, title)
            putExtra(EXTRA_REMINDER_SLOT, slot)
            putExtra(EXTRA_OCCURRENCE_DATE, occurrenceDate)
        }
        return android.app.PendingIntent.getBroadcast(
            context,
            "$taskId#$slot#$occurrenceDate#$action".hashCode(),
            intent,
            android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE,
        )
    }

    companion object {
        const val ACTION_COMPLETE = "com.qinghui.tasks.action.COMPLETE"
        const val ACTION_SNOOZE = "com.qinghui.tasks.action.SNOOZE"
        const val ACTION_SNOOZE_TRIGGER = "com.qinghui.tasks.action.SNOOZE_TRIGGER"
        const val EXTRA_TASK_ID = "task_id"
        const val EXTRA_TITLE = "task_title"
        const val EXTRA_REMINDER_SLOT = "reminder_slot"
        const val EXTRA_OCCURRENCE_DATE = "occurrence_date"
    }
}
