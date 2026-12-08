package com.qinghui.tasks

/** Selection state for the recently deleted page. Kept free of Android types for JVM tests. */
internal data class RecentlyDeletedSelection(
    val active: Boolean = false,
    val ids: Set<String> = emptySet(),
) {
    val count: Int
        get() = ids.size

    fun start(): RecentlyDeletedSelection = copy(active = true, ids = emptySet())

    fun exit(): RecentlyDeletedSelection = RecentlyDeletedSelection()

    fun toggle(id: String): RecentlyDeletedSelection =
        if (!active) this else copy(ids = if (id in ids) ids - id else ids + id)

    fun toggleAll(availableIds: Collection<String>): RecentlyDeletedSelection {
        if (!active) return this
        val available = availableIds.toSet()
        return copy(ids = if (available.isNotEmpty() && available.all(ids::contains)) emptySet() else available)
    }

    fun allSelected(availableIds: Collection<String>): Boolean {
        val available = availableIds.toSet()
        return available.isNotEmpty() && available.all(ids::contains)
    }

    fun selectedIds(availableIds: Collection<String>): Set<String> = ids intersect availableIds.toSet()
}
