package com.qinghui.tasks.data

import java.time.Instant

// Server/S3/backup payloads mix epoch millis and ISO-8601 strings; treat zero/negative as absent.
internal fun taskTimestamp(value: Any?): Long? = when (value) {
    is Number -> value.toLong()
    is String -> value.toLongOrNull() ?: runCatching { Instant.parse(value).toEpochMilli() }.getOrNull()
    else -> null
}?.takeIf { it > 0 }

internal fun Long.toTaskInstant(): String = Instant.ofEpochMilli(this).toString()
