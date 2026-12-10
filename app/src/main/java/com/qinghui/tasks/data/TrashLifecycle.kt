package com.qinghui.tasks.data

import com.qinghui.tasks.interaction.QhInteractionRules
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter

internal fun normalizeTrashRetentionDays(days: Int): Int =
    days.takeIf { it in QhInteractionRules.trashRetentionDays } ?: QhInteractionRules.trashRetentionDefaultDays

internal fun trashRetentionCutoff(now: Long, retentionDays: Int): Long? {
    // 0 means "keep trash forever"; otherwise return the oldest timestamp still allowed.
    val days = normalizeTrashRetentionDays(retentionDays)
    if (days == 0) return null
    return now - days * 24L * 60L * 60L * 1000L
}

internal fun isTrashExpired(
    deletedAt: Long?,
    updatedAt: Long,
    now: Long,
    retentionDays: Int,
): Boolean {
    val cutoff = trashRetentionCutoff(now, retentionDays) ?: return false
    // Rows upgraded before deleted_at existed fall back to updated_at, matching the migration.
    return (deletedAt ?: updatedAt) <= cutoff
}

private val trashDeletionFormatter = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm")

internal fun formatTrashDeletedAt(timestamp: Long): String =
    Instant.ofEpochMilli(timestamp).atZone(ZoneId.systemDefault()).format(trashDeletionFormatter)
