package com.qinghui.tasks

import android.content.Context
import android.provider.Settings
import com.qinghui.tasks.interaction.QhInteractionRules

internal fun qhCompletionHoldMillis(context: Context): Long {
    val scale = runCatching {
        Settings.Global.getFloat(
            context.contentResolver,
            Settings.Global.ANIMATOR_DURATION_SCALE,
            1f,
        )
    }.getOrDefault(1f)
    return if (scale == 0f) 0L else QhInteractionRules.completionHoldMillis.toLong()
}
