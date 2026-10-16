package com.qinghui.tasks.notifications

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import com.qinghui.tasks.MainActivity
import com.qinghui.tasks.data.TaskDatabase
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(
                    NotificationScheduler.channelId(),
                    "任务提醒",
                    NotificationManager.IMPORTANCE_HIGH,
                ).apply { description = "清辉清单的到期任务提醒" },
            )
        }
        if (Build.VERSION.SDK_INT >= 33 &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) return

        val title = intent.getStringExtra(EXTRA_TITLE).orEmpty().ifBlank { "任务提醒" }
        val openApp = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val contentIntent = android.app.PendingIntent.getActivity(
            context,
            0,
            openApp,
            android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE,
        )
        val notification = NotificationCompat.Builder(context, NotificationScheduler.channelId())
            .setSmallIcon(android.R.drawable.ic_popup_reminder)
            .setContentTitle("清辉清单")
            .setContentText(title)
            .setStyle(NotificationCompat.BigTextStyle().bigText(title))
            .setContentIntent(contentIntent)
            .setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .build()
        val taskId = intent.getStringExtra(EXTRA_TASK_ID).orEmpty()
        val slot = intent.getIntExtra(EXTRA_REMINDER_SLOT, 0)
        NotificationManagerCompat.from(context).notify(NotificationScheduler.notificationId(taskId, slot), notification)
        val occurrenceDate = intent.getStringExtra(EXTRA_OCCURRENCE_DATE).orEmpty()
        if (occurrenceDate.isNotBlank()) {
            val pending = goAsync()
            CoroutineScope(SupervisorJob() + Dispatchers.IO).launch {
                try {
                    val task = TaskDatabase(context).byId(taskId)
                    if (task != null) NotificationScheduler.scheduleNextRepeatSlot(context, task, slot, occurrenceDate)
                } finally {
                    pending.finish()
                }
            }
        }
    }

    companion object {
        const val EXTRA_TASK_ID = "task_id"
        const val EXTRA_TITLE = "task_title"
        const val EXTRA_REMINDER_SLOT = "reminder_slot"
        const val EXTRA_OCCURRENCE_DATE = "occurrence_date"
    }
}
