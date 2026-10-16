package com.qinghui.tasks.notifications

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.qinghui.tasks.data.TaskDatabase

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED) return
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
}
