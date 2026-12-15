// Android additive JSON restore. Run all writes with DAOs from the same SQLite transaction.
package com.qinghui.tasks.data

import org.json.JSONObject

internal data class TaskBackupRestoreResult(
    val importedTasks: List<Task>,
    val categories: Int,
    val projects: Int,
    val kanbanStatuses: Int,
    val filters: Int,
)

internal fun mergeBackupMetadata(
    payload: TaskBackupPayload,
    importedTasks: List<Task>,
    metadata: MetadataDao,
    organizer: OrganizerStore,
): TaskBackupRestoreResult {
    val categories = metadata.categories()
    val categoryIds = categories.mapTo(hashSetOf()) { it.id }
    val newCategories = payload.categories.filter { categoryIds.add(it.id) }
    if (newCategories.isNotEmpty()) metadata.saveCategories(categories + newCategories, markDirty = true)

    val legacyProjects = metadata.projects()
    val localProjects = organizer.projectOverlay(legacyProjects)
    val mergedProjects = legacyProjects.associateByTo(linkedMapOf()) { it.id }
    val localProjectsById = localProjects.associateBy { it.id }
    val localTagIds = legacyProjects.flatMap { it.tags }.mapTo(hashSetOf()) { it.id }
    val columns = organizer.boardColumnOverlay(metadata.kanbanStatuses())
    val columnIds = columns.mapTo(hashSetOf()) { it.projectId to it.id }
    val newColumns = payload.kanbanStatuses.filter { columnIds.add(it.projectId to it.id) }
    if (newColumns.isNotEmpty()) metadata.saveKanbanStatuses(columns + newColumns)

    val folders = metadata.folders()
    val folderIds = folders.mapTo(hashSetOf()) { it.id }
    val newFolders = payload.projectFolders.filter { folderIds.add(it.id) }
    if (newFolders.isNotEmpty()) metadata.saveFolders(folders + newFolders)

    val filters = metadata.savedFilters()
    val filterIds = filters.mapTo(hashSetOf()) { it.id }
    val newFilters = payload.taskFilters.count { filterIds.add(it.id) }
    val mergedFilters = mergeSavedFilters(filters, payload.taskFilters)
    if (mergedFilters != filters) metadata.saveSavedFilters(mergedFilters, markDirty = true)

    for (item in payload.organizer) {
        val kind = OrganizerKind.fromWire(item.kind) ?: continue
        val key = OrganizerKey(kind, item.id)
        val local = organizer.row(key)
        // Old organizer snapshots without a timestamp only fill missing rows.
        if (local == null || item.updatedAt > local.editedAt) {
            organizer.edit(key, JSONObject(item.data))
        }
    }
    // Organizer rows (including tombstones) take precedence over legacy embedded tags.
    organizer.rows(OrganizerKind.Tag).mapTo(localTagIds) { it.key.id }
    val newTagRows = buildMap<OrganizerKey, JSONObject> {
        for (incoming in payload.projects) {
            val local = localProjectsById[incoming.id]
            val legacy = mergedProjects[incoming.id]
            val newTags = incoming.tags.filter { localTagIds.add(it.id) }
            if (local == null || newTags.isNotEmpty()) {
                val base = legacy ?: local?.copy(tags = emptyList()) ?: incoming.copy(tags = emptyList())
                mergedProjects[incoming.id] = base.copy(tags = base.tags + newTags)
            }
            newTags.forEach { put(OrganizerKey(OrganizerKind.Tag, it.id), it.organizerData(incoming.id)) }
        }
    }
    val projectRows = mergedProjects.values.toList()
    if (projectRows != legacyProjects) metadata.saveProjects(projectRows)
    if (newTagRows.isNotEmpty()) organizer.importIfMissing(newTagRows)

    return TaskBackupRestoreResult(
        importedTasks = importedTasks,
        categories = newCategories.size,
        projects = payload.projects.count { it.id !in localProjectsById },
        kanbanStatuses = newColumns.size,
        filters = newFilters,
    )
}
