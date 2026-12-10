// One-time, idempotent backfill of legacy Android SharedPreferences metadata into SQLite.
// Android-only migration: Harmony stores metadata in its task database from first launch and
// falls back to the shared control-policy defaults, so it has no equivalent bootstrap step.
package com.qinghui.tasks.data

import android.content.Context
import org.json.JSONArray

/**
 * One-time backfill from the legacy SharedPreferences metadata files into SQLite.
 *
 * The migration is idempotent: [MetadataDao.seed] replaces every domain and writes the
 * [MetadataFlags.MIGRATION_APPLIED] marker in one transaction, so an interrupted run is simply
 * repeated. Once the marker exists the legacy files are never read again.
 */
internal object MetadataBootstrap {
    fun initialize(dao: MetadataDao, snapshot: () -> MetadataPrefsSnapshot) {
        // The marker is written by seed() in the same transaction as the rows; once it exists the
        // legacy SharedPreferences files are never read again.
        if (dao.migrationApplied()) return
        dao.seed(buildSeed(snapshot()))
    }

    fun buildSeed(snapshot: MetadataPrefsSnapshot): MetadataSeed = MetadataSeed(
        projects = parseProjectsJson(snapshot.projectsJson),
        projectsSaved = snapshot.projectsPresent,
        categories = parseCategoriesJson(snapshot.categoriesJson),
        categoriesSaved = snapshot.categoriesPresent,
        categoriesPending = snapshot.categoriesPending,
        kanbanStatuses = parseKanbanStatusesJson(snapshot.kanbanStatusesJson),
        kanbanStatusesSaved = snapshot.kanbanStatusesPresent,
        folders = parseFoldersJson(snapshot.foldersJson),
        foldersSaved = snapshot.foldersPresent,
        filters = parseSavedFiltersJson(snapshot.filtersJson),
        filtersSaved = snapshot.filtersPresent,
        filtersPending = snapshot.filtersPending,
        hiddenFilterKeys = snapshot.hiddenFilterKeys,
    )

    /** Empty or malformed JSON falls back to the inbox project, matching the legacy store. */
    fun parseProjectsJson(raw: String?): List<TaskProject> {
        if (raw == null) return TaskProject.defaultProjects
        val parsed = runCatching {
            val array = JSONArray(raw)
            buildList {
                for (index in 0 until array.length()) {
                    val item = array.optJSONObject(index) ?: continue
                    val id = item.optString("id", "").takeUnless { it == "null" }.orEmpty()
                    if (id.isBlank()) continue
                    val name = item.optString("name", id).takeUnless { it == "null" }.orEmpty().ifBlank { id }
                    val color = item.optString("color", "#5479D4").takeUnless { it == "null" }.orEmpty()
                        .ifBlank { "#5479D4" }
                    add(
                        TaskProject(
                            id = id,
                            name = name,
                            color = color,
                            sort = item.optInt("sort", 0),
                            folderId = item.optString("folderId", "").takeUnless { it == "null" }.orEmpty(),
                            tags = parseProjectTags(item.optJSONArray("tags")),
                            modifiedAt = item.optLong("modifiedAt", 0L),
                            archived = item.optBoolean("archived", false),
                        ),
                    )
                }
            }.distinctBy { it.id }
        }.getOrDefault(emptyList())
        val projects = parsed.ifEmpty { TaskProject.defaultProjects }
        return if (projects.any { it.id == "inbox" }) projects else projects + TaskProject.defaultProjects
    }

    fun parseCategoriesJson(raw: String?): List<TaskCategory> {
        if (raw == null) return TaskCategory.defaultCategories
        return runCatching {
            val array = JSONArray(raw)
            buildList {
                for (index in 0 until array.length()) {
                    val item = array.optJSONObject(index) ?: continue
                    val id = item.optString("id", "").takeUnless { it == "null" }.orEmpty()
                    if (id.isBlank()) continue
                    val name = item.optString("name", id).takeUnless { it == "null" }.orEmpty().ifBlank { id }
                    val color = item.optString("color", "#27AE60").takeUnless { it == "null" }.orEmpty()
                        .ifBlank { "#27AE60" }
                    val icon = item.optString("icon", "").takeUnless { it == "null" }.orEmpty()
                    add(
                        TaskCategory(
                            id = id,
                            name = name,
                            color = color,
                            icon = icon,
                            updatedAt = item.optLong("updatedAt", 0L),
                            deletedAt = if (item.isNull("deletedAt")) {
                                null
                            } else {
                                item.optLong("deletedAt").takeIf { it > 0L }
                            },
                        ),
                    )
                }
            }.distinctBy { it.id }
        }.getOrDefault(emptyList()).ifEmpty { TaskCategory.defaultCategories }
    }

    fun parseKanbanStatusesJson(raw: String?): List<TaskKanbanStatus> {
        if (raw == null) return TaskKanbanStatus.defaultStatuses
        return runCatching { JSONArray(raw).readKanbanStatuses() }
            .getOrDefault(emptyList())
            .ifEmpty { TaskKanbanStatus.defaultStatuses }
    }

    fun parseFoldersJson(raw: String?): List<ProjectFolder> {
        if (raw == null) return emptyList()
        return runCatching {
            val array = JSONArray(raw)
            buildList {
                for (index in 0 until array.length()) {
                    val item = array.optJSONObject(index) ?: continue
                    val id = item.optString("id", "").takeUnless { it == "null" }.orEmpty()
                    if (id.isBlank()) continue
                    add(
                        ProjectFolder(
                            id = id,
                            name = item.optString("name", id).takeUnless { it == "null" }.orEmpty().ifBlank { id },
                            sort = item.optInt("sort", 0),
                            parentId = item.optString("parentId", "").takeUnless { it == "null" }.orEmpty(),
                            icon = item.optString("icon", "📂").takeUnless { it == "null" }.orEmpty().ifBlank { "📂" },
                            collapsed = item.optBoolean("collapsed", false),
                        ),
                    )
                }
            }.distinctBy { it.id }
                .sortedWith(compareBy<ProjectFolder> { it.sort }.thenBy { it.name })
        }.getOrDefault(emptyList())
    }

    fun parseSavedFiltersJson(raw: String?): List<SavedTaskFilter> {
        if (raw == null) return emptyList()
        return runCatching {
            val array = JSONArray(raw)
            buildList {
                for (index in 0 until array.length()) {
                    val item = array.optJSONObject(index) ?: continue
                    parseSavedTaskFilter(item)?.let(::add)
                }
            }.distinctBy { it.id }
        }.getOrDefault(emptyList())
    }
}

/** Reads the legacy metadata SharedPreferences once during the SQLite backfill. */
internal object AndroidMetadataPreferences {
    fun read(context: Context): MetadataPrefsSnapshot {
        // `contains` is captured alongside the value: an absent key means "never customized" and
        // must not overwrite the defaults with an empty list.
        val projects = context.getSharedPreferences("task_projects", Context.MODE_PRIVATE)
        val categories = context.getSharedPreferences("task_categories", Context.MODE_PRIVATE)
        val statuses = context.getSharedPreferences("task_kanban_statuses", Context.MODE_PRIVATE)
        val folders = context.getSharedPreferences("project_folders", Context.MODE_PRIVATE)
        val filters = context.getSharedPreferences("task_filters", Context.MODE_PRIVATE)
        return MetadataPrefsSnapshot(
            projectsJson = projects.getString("projects_json", null),
            projectsPresent = projects.contains("projects_json"),
            categoriesJson = categories.getString("categories_json", null),
            categoriesPresent = categories.contains("categories_json"),
            categoriesPending = categories.getBoolean("categories_pending_sync", false),
            kanbanStatusesJson = statuses.getString("kanban_statuses_json", null),
            kanbanStatusesPresent = statuses.contains("kanban_statuses_json"),
            foldersJson = folders.getString("folders_json", null),
            foldersPresent = folders.contains("folders_json"),
            filtersJson = filters.getString("saved_filters_json", null),
            filtersPresent = filters.contains("saved_filters_json"),
            filtersPending = filters.getBoolean("filters_pending_sync", false),
            hiddenFilterKeys = filters.getStringSet("hidden_navigation_filter_keys", emptySet()).orEmpty().toSet(),
        )
    }
}
