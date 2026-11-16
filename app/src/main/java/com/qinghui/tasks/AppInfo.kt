package com.qinghui.tasks

import android.content.Context

internal fun appVersionName(context: Context): String = runCatching {
    context.packageManager.getPackageInfo(context.packageName, 0).versionName.orEmpty()
}.getOrDefault("")

internal fun appVersionLabel(context: Context): String =
    appVersionName(context).ifBlank { "未知版本" }
