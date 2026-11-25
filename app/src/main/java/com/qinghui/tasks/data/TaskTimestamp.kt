package com.qinghui.tasks.data

import java.time.Instant

internal fun taskTimestamp(value: Any?): Long? = when (value) {
    is Number -> value.toLong()
    is String -> value.toLongOrNull() ?: runCatching { Instant.parse(value).toEpochMilli() }.getOrNull()
    else -> null
}?.takeIf { it > 0 }

internal fun Long.toTaskInstant(): String = Instant.ofEpochMilli(this).toString()
