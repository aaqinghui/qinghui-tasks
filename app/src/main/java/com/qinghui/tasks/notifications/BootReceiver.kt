// AlarmManager does not persist alarms across reboot, app update or manual clock/timezone changes,
// so re-arm every incomplete task on those broadcasts. Reminder ids are deterministic, which makes
// re-scheduling idempotent.
// Harmony counterpart: harmony/entry/src/main/ets/reminders/ReminderService.ets (reminderAgentManager
// has different persistence semantics, so its own restart handling applies).
package com.qinghui.tasks.notifications

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.qinghui.tasks.data.TaskDatabase

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action !in RESCHEDULE_ACTIONS) return
        val pending = goAsync()
        Thread {
            try {
                TaskDatabase(context).use { database ->
                    database.all().filter { !it.completed }.forEach { NotificationScheduler.schedule(context, it) }
                }
            } finally {
                pending.finish()
            }
        }.start()
    }

    private companion object {
        val RESCHEDULE_ACTIONS = setOf(
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
        )
    }
}
