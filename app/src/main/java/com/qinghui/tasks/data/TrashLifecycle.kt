package com.qinghui.tasks.data

import com.qinghui.tasks.interaction.QhInteractionRules

internal fun normalizeTrashRetentionDays(days: Int): Int =
    days.takeIf { it in QhInteractionRules.trashRetentionDays } ?: QhInteractionRules.trashRetentionDefaultDays

internal fun trashRetentionCutoff(now: Long, retentionDays: Int): Long? {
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
    return (deletedAt ?: updatedAt) <= cutoff
}
