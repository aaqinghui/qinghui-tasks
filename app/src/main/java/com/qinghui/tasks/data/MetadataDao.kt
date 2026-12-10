package com.qinghui.tasks.data

/**
 * Keys persisted in the `metadata_state` table. Boolean flags use "1"/"0"; the hidden filter
 * keys entry stores a JSON array string.
 */
internal object MetadataFlags {
    const val MIGRATION_APPLIED = "metadata_backfill_v1"
    const val PROJECTS_SAVED = "projects_saved"
    const val CATEGORIES_SAVED = "categories_saved"
    const val CATEGORIES_PENDING = "categories_pending_sync"
    const val KANBAN_STATUSES_SAVED = "kanban_statuses_saved"
    const val FOLDERS_SAVED = "folders_saved"
    const val FILTERS_SAVED = "filters_saved"
    const val FILTERS_PENDING = "filters_pending_sync"
    const val HIDDEN_FILTER_KEYS = "hidden_navigation_filter_keys"
}

/**
 * Snapshot of the legacy SharedPreferences metadata files. Only the one-time backfill reads
 * these values; production stores read and write SQLite through [MetadataDao].
 */
internal data class MetadataPrefsSnapshot(
    val projectsJson: String? = null,
    val projectsPresent: Boolean = false,
    val categoriesJson: String? = null,
    val categoriesPresent: Boolean = false,
    val categoriesPending: Boolean = false,
    val kanbanStatusesJson: String? = null,
    val kanbanStatusesPresent: Boolean = false,
    val foldersJson: String? = null,
    val foldersPresent: Boolean = false,
    val filtersJson: String? = null,
    val filtersPresent: Boolean = false,
    val filtersPending: Boolean = false,
    val hiddenFilterKeys: Set<String> = emptySet(),
)

/** Fully parsed metadata written by the one-time backfill in a single transaction. */
internal data class MetadataSeed(
    val projects: List<TaskProject>,
    val projectsSaved: Boolean,
    val categories: List<TaskCategory>,
    val categoriesSaved: Boolean,
    val categoriesPending: Boolean,
    val kanbanStatuses: List<TaskKanbanStatus>,
    val kanbanStatusesSaved: Boolean,
    val folders: List<ProjectFolder>,
    val foldersSaved: Boolean,
    val filters: List<SavedTaskFilter>,
    val filtersSaved: Boolean,
    val filtersPending: Boolean,
    val hiddenFilterKeys: Set<String>,
)

/**
 * Storage boundary for project/category/kanban/folder/saved-filter metadata.
 *
 * Implementations must keep each write and its pending/saved marker in one transaction. The
 * interface is plain Kotlin so JVM tests can exercise the store semantics with an in-memory
 * implementation instead of Robolectric.
 */
internal interface MetadataDao {
    fun migrationApplied(): Boolean

    /** Replaces every metadata domain and records the migration marker atomically. */
    fun seed(seed: MetadataSeed)

    fun projects(): List<TaskProject>
    fun saveProjects(projects: List<TaskProject>)
    fun projectsSaved(): Boolean

    fun categories(): List<TaskCategory>
    fun saveCategories(categories: List<TaskCategory>, markDirty: Boolean)
    fun categoriesSaved(): Boolean
    fun categoriesPending(): Boolean
    fun markCategoriesSynced()

    fun kanbanStatuses(): List<TaskKanbanStatus>
    fun saveKanbanStatuses(statuses: List<TaskKanbanStatus>)
    fun kanbanStatusesSaved(): Boolean

    fun folders(): List<ProjectFolder>
    fun saveFolders(folders: List<ProjectFolder>)
    fun foldersSaved(): Boolean

    /** Returns every saved filter, including tombstones. */
    fun savedFilters(): List<SavedTaskFilter>
    fun saveSavedFilters(filters: List<SavedTaskFilter>, markDirty: Boolean)
    fun filtersSaved(): Boolean
    fun filtersPending(): Boolean
    fun markFiltersSynced()

    fun hiddenFilterKeys(): Set<String>
    fun setHiddenFilterKeys(keys: Set<String>)
}
