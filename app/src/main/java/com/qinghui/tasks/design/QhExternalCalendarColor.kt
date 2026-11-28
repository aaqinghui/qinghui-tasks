package com.qinghui.tasks.design

import androidx.compose.ui.graphics.Color
import androidx.compose.runtime.Composable
import com.qinghui.tasks.Blue
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.isExternalCalendarTask

internal fun qhExternalColor(raw: String, fallback: Color): Color =
    raw.takeIf { it.length == 7 && it.startsWith("#") }
        ?.let { runCatching { Color(android.graphics.Color.parseColor(it)) }.getOrNull() }
        ?: fallback

@Composable
internal fun qhExternalColor(raw: String): Color = qhExternalColor(raw, Blue)

internal fun Task.qhExternalAccent(fallback: Color): Color =
    if (isExternalCalendarTask(this)) qhExternalColor(externalCalendarColor, fallback) else fallback

@Composable
internal fun Task.qhExternalAccent(): Color = qhExternalAccent(Blue)
