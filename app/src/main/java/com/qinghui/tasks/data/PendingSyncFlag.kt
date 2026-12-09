package com.qinghui.tasks.data

/**
 * Tracks whether a local metadata domain (categories, saved filters) has edits that have not
 * reached the configured remote yet. Kept as a plain value so stores can persist it and JVM
 * tests can exercise the transitions without an Android Context.
 */
internal class PendingSyncFlag(
    private val read: () -> Boolean,
    private val write: (Boolean) -> Unit,
) {
    fun isPending(): Boolean = read()

    fun markDirty() {
        if (!read()) write(true)
    }

    fun markSynced() {
        if (read()) write(false)
    }
}
