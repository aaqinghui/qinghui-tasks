package com.qinghui.tasks.data

import android.content.Context
import android.content.Intent

object TaskEvents {
    const val ACTION_TASKS_CHANGED = "com.qinghui.tasks.action.TASKS_CHANGED"

    // Explicit package: only this app's receivers refresh, and the broadcast is not exported.
    fun notifyChanged(context: Context) {
        context.sendBroadcast(Intent(ACTION_TASKS_CHANGED).setPackage(context.packageName))
    }
}
