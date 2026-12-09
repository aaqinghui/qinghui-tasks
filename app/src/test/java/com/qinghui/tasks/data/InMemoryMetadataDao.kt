package com.qinghui.tasks.data

/**
 * JVM-only [MetadataDao] used by migration and store-semantics tests. It mirrors the SQLite
 * defaults (inbox, default categories/statuses) and flag transitions without Android.
 */
internal class InMemoryMetadataDao : MetadataDao {
    private var applied = false
    private var projectRows: List<TaskProject> = emptyList()
    private var categoryRows: List<TaskCategory> = emptyList()
    private var kanbanRows: List<TaskKanbanStatus> = emptyList()
    private var folderRows: List<ProjectFolder> = emptyList()
    private var filterRows: List<SavedTaskFilter> = emptyList()
    private val state = mutableMapOf<String, String>()

    override fun migrationApplied(): Boolean = applied

    override fun seed(seed: MetadataSeed) {
        projectRows = seed.projects.distinctBy { it.id }
        categoryRows = seed.categories.distinctBy { it.id }
        kanbanRows = seed.kanbanStatuses.distinctBy { it.projectId to it.id }
        folderRows = seed.folders.distinctBy { it.id }
        filterRows = seed.filters.distinctBy { it.id }
        setFlag(MetadataFlags.PROJECTS_SAVED, seed.projectsSaved)
        setFlag(MetadataFlags.CATEGORIES_SAVED, seed.categoriesSaved)
        setFlag(MetadataFlags.CATEGORIES_PENDING, seed.categoriesPending)
        setFlag(MetadataFlags.KANBAN_STATUSES_SAVED, seed.kanbanStatusesSaved)
        setFlag(MetadataFlags.FOLDERS_SAVED, seed.foldersSaved)
        setFlag(MetadataFlags.FILTERS_SAVED, seed.filtersSaved)
        setFlag(MetadataFlags.FILTERS_PENDING, seed.filtersPending)
        hiddenKeys = seed.hiddenFilterKeys
        applied = true
    }

    override fun projects(): List<TaskProject> {
        if (projectRows.isEmpty()) return TaskProject.defaultProjects
        return if (projectRows.any { it.id == "inbox" }) projectRows else projectRows + TaskProject.defaultProjects
    }

    override fun saveProjects(projects: List<TaskProject>) {
        projectRows = projects.distinctBy { it.id }
        setFlag(MetadataFlags.PROJECTS_SAVED, true)
    }

    override fun projectsSaved(): Boolean = flag(MetadataFlags.PROJECTS_SAVED)

    override fun categories(): List<TaskCategory> =
        categoryRows.ifEmpty { TaskCategory.defaultCategories }

    override fun saveCategories(categories: List<TaskCategory>, markDirty: Boolean) {
        categoryRows = categories.distinctBy { it.id }
        setFlag(MetadataFlags.CATEGORIES_SAVED, true)
        if (markDirty) setFlag(MetadataFlags.CATEGORIES_PENDING, true)
    }

    override fun categoriesSaved(): Boolean = flag(MetadataFlags.CATEGORIES_SAVED)

    override fun categoriesPending(): Boolean = flag(MetadataFlags.CATEGORIES_PENDING)

    override fun markCategoriesSynced() {
        setFlag(MetadataFlags.CATEGORIES_PENDING, false)
    }

    override fun kanbanStatuses(): List<TaskKanbanStatus> =
        kanbanRows.ifEmpty { TaskKanbanStatus.defaultStatuses }

    override fun saveKanbanStatuses(statuses: List<TaskKanbanStatus>) {
        kanbanRows = statuses.distinctBy { it.projectId to it.id }
        setFlag(MetadataFlags.KANBAN_STATUSES_SAVED, true)
    }

    override fun kanbanStatusesSaved(): Boolean = flag(MetadataFlags.KANBAN_STATUSES_SAVED)

    override fun folders(): List<ProjectFolder> = folderRows

    override fun saveFolders(folders: List<ProjectFolder>) {
        folderRows = folders.distinctBy { it.id }
        setFlag(MetadataFlags.FOLDERS_SAVED, true)
    }

    override fun foldersSaved(): Boolean = flag(MetadataFlags.FOLDERS_SAVED)

    override fun savedFilters(): List<SavedTaskFilter> = filterRows

    override fun saveSavedFilters(filters: List<SavedTaskFilter>, markDirty: Boolean) {
        filterRows = filters.distinctBy { it.id }
        setFlag(MetadataFlags.FILTERS_SAVED, true)
        if (markDirty) setFlag(MetadataFlags.FILTERS_PENDING, true)
    }

    override fun filtersSaved(): Boolean = flag(MetadataFlags.FILTERS_SAVED)

    override fun filtersPending(): Boolean = flag(MetadataFlags.FILTERS_PENDING)

    override fun markFiltersSynced() {
        setFlag(MetadataFlags.FILTERS_PENDING, false)
    }

    private var hiddenKeys: Set<String> = emptySet()

    override fun hiddenFilterKeys(): Set<String> = hiddenKeys

    override fun setHiddenFilterKeys(keys: Set<String>) {
        hiddenKeys = keys
    }

    private fun flag(key: String): Boolean = state[key] == "1"

    private fun setFlag(key: String, value: Boolean) {
        state[key] = if (value) "1" else "0"
    }
}
