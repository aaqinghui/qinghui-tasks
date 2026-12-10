// SQLite metadata store: projects/tags, categories, kanban columns, folders and saved filters.
// Domain snapshots are replaced whole; each write updates the matching saved/pending marker in
// the same transaction so sync flags cannot drift from rows. Empty tables mean "not seeded yet"
// and reads fall back to shared defaults; MetadataBootstrap does the one-time legacy backfill.
// Harmony counterpart: harmony/entry/src/main/ets/data/TaskRepository.ets (same metadata domains
// and control-policy defaults).
package com.qinghui.tasks.data

import android.content.ContentValues
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import org.json.JSONArray
import org.json.JSONObject

/**
 * SQLite implementation of [MetadataDao]. Every public write opens (or joins) a transaction so
 * the rows and their saved/pending markers cannot diverge.
 */
internal class SqliteMetadataDao(private val db: SQLiteDatabase) : MetadataDao {
    override fun migrationApplied(): Boolean = flag(MetadataFlags.MIGRATION_APPLIED)

    override fun seed(seed: MetadataSeed) = inTransaction {
        replaceProjects(seed.projects)
        replaceCategories(seed.categories)
        replaceKanbanStatuses(seed.kanbanStatuses)
        replaceFolders(seed.folders)
        replaceSavedFilters(seed.filters)
        setFlag(MetadataFlags.PROJECTS_SAVED, seed.projectsSaved)
        setFlag(MetadataFlags.CATEGORIES_SAVED, seed.categoriesSaved)
        setFlag(MetadataFlags.CATEGORIES_PENDING, seed.categoriesPending)
        setFlag(MetadataFlags.KANBAN_STATUSES_SAVED, seed.kanbanStatusesSaved)
        setFlag(MetadataFlags.FOLDERS_SAVED, seed.foldersSaved)
        setFlag(MetadataFlags.FILTERS_SAVED, seed.filtersSaved)
        setFlag(MetadataFlags.FILTERS_PENDING, seed.filtersPending)
        putState(MetadataFlags.HIDDEN_FILTER_KEYS, encodeKeys(seed.hiddenFilterKeys))
        setFlag(MetadataFlags.MIGRATION_APPLIED, true)
    }

    override fun projects(): List<TaskProject> {
        val projects = db.query(
            "metadata_projects", null, null, null, null, null, "sort ASC, id ASC",
        ).use { cursor ->
            buildList {
                while (cursor.moveToNext()) {
                    val project = cursor.toProject()
                    add(project.copy(tags = readProjectTags(project.id)))
                }
            }
        }
        if (projects.isEmpty()) return TaskProject.defaultProjects
        // Tasks may reference the inbox even after a partial restore; always expose it.
        return if (projects.any { it.id == "inbox" }) projects else projects + TaskProject.defaultProjects
    }

    override fun saveProjects(projects: List<TaskProject>) = inTransaction {
        replaceProjects(projects)
        setFlag(MetadataFlags.PROJECTS_SAVED, true)
    }

    override fun projectsSaved(): Boolean = flag(MetadataFlags.PROJECTS_SAVED)

    override fun categories(): List<TaskCategory> = db.query(
        "metadata_categories", null, null, null, null, null, "sort_index ASC, id ASC",
    ).use { cursor ->
        buildList { while (cursor.moveToNext()) add(cursor.toCategory()) }
    }.ifEmpty { TaskCategory.defaultCategories }

    override fun saveCategories(categories: List<TaskCategory>, markDirty: Boolean) = inTransaction {
        replaceCategories(categories)
        setFlag(MetadataFlags.CATEGORIES_SAVED, true)
        if (markDirty) setFlag(MetadataFlags.CATEGORIES_PENDING, true)
    }

    override fun categoriesSaved(): Boolean = flag(MetadataFlags.CATEGORIES_SAVED)

    override fun categoriesPending(): Boolean = flag(MetadataFlags.CATEGORIES_PENDING)

    override fun markCategoriesSynced() = inTransaction {
        setFlag(MetadataFlags.CATEGORIES_PENDING, false)
    }

    override fun kanbanStatuses(): List<TaskKanbanStatus> = db.query(
        "metadata_kanban_statuses", null, null, null, null, null, "sort ASC, id ASC",
    ).use { cursor ->
        buildList { while (cursor.moveToNext()) add(cursor.toKanbanStatus()) }
    }.ifEmpty { TaskKanbanStatus.defaultStatuses }

    override fun saveKanbanStatuses(statuses: List<TaskKanbanStatus>) = inTransaction {
        replaceKanbanStatuses(statuses)
        setFlag(MetadataFlags.KANBAN_STATUSES_SAVED, true)
    }

    override fun kanbanStatusesSaved(): Boolean = flag(MetadataFlags.KANBAN_STATUSES_SAVED)

    override fun folders(): List<ProjectFolder> = db.query(
        "metadata_project_folders", null, null, null, null, null, "sort ASC, name ASC, id ASC",
    ).use { cursor -> buildList { while (cursor.moveToNext()) add(cursor.toFolder()) } }

    override fun saveFolders(folders: List<ProjectFolder>) = inTransaction {
        replaceFolders(folders)
        setFlag(MetadataFlags.FOLDERS_SAVED, true)
    }

    override fun foldersSaved(): Boolean = flag(MetadataFlags.FOLDERS_SAVED)

    override fun savedFilters(): List<SavedTaskFilter> = db.query(
        "metadata_saved_filters", null, null, null, null, null, "sort_index ASC, id ASC",
    ).use { cursor -> buildList { while (cursor.moveToNext()) add(cursor.toSavedFilter()) } }

    override fun saveSavedFilters(filters: List<SavedTaskFilter>, markDirty: Boolean) = inTransaction {
        replaceSavedFilters(filters)
        setFlag(MetadataFlags.FILTERS_SAVED, true)
        if (markDirty) setFlag(MetadataFlags.FILTERS_PENDING, true)
    }

    override fun filtersSaved(): Boolean = flag(MetadataFlags.FILTERS_SAVED)

    override fun filtersPending(): Boolean = flag(MetadataFlags.FILTERS_PENDING)

    override fun markFiltersSynced() = inTransaction {
        setFlag(MetadataFlags.FILTERS_PENDING, false)
    }

    override fun hiddenFilterKeys(): Set<String> = runCatching {
        // Corrupt JSON must not crash navigation; an empty set simply shows every filter.
        val raw = state(MetadataFlags.HIDDEN_FILTER_KEYS) ?: return emptySet()
        val array = JSONArray(raw)
        buildSet {
            for (index in 0 until array.length()) {
                val key = array.optString(index, "")
                if (key.isNotBlank()) add(key)
            }
        }
    }.getOrDefault(emptySet())

    override fun setHiddenFilterKeys(keys: Set<String>) = inTransaction {
        putState(MetadataFlags.HIDDEN_FILTER_KEYS, encodeKeys(keys))
    }

    private fun replaceProjects(projects: List<TaskProject>) {
        // Snapshot replacement: delete first so removed rows and tags disappear, then insert with
        // deduplicated ids because callers merge local and remote lists.
        db.delete("metadata_projects", null, null)
        db.delete("metadata_project_tags", null, null)
        projects.distinctBy { it.id }.forEach { project ->
            db.insertWithOnConflict(
                "metadata_projects",
                null,
                ContentValues().apply {
                    put("id", project.id)
                    put("name", project.name)
                    put("color", project.color)
                    put("sort", project.sort)
                    put("folder_id", project.folderId)
                    put("modified_at", project.modifiedAt)
                    put("archived", if (project.archived) 1 else 0)
                },
                SQLiteDatabase.CONFLICT_REPLACE,
            )
            project.tags.distinctBy { it.id }.forEachIndexed { index, tag ->
                db.insertWithOnConflict(
                    "metadata_project_tags",
                    null,
                    ContentValues().apply {
                        put("project_id", project.id)
                        put("tag_id", tag.id)
                        put("name", tag.name)
                        put("color", tag.color)
                        put("sort_index", index)
                    },
                    SQLiteDatabase.CONFLICT_REPLACE,
                )
            }
        }
    }

    private fun replaceCategories(categories: List<TaskCategory>) {
        db.delete("metadata_categories", null, null)
        categories.distinctBy { it.id }.forEachIndexed { index, category ->
            db.insertWithOnConflict(
                "metadata_categories",
                null,
                ContentValues().apply {
                    put("id", category.id)
                    put("name", category.name)
                    put("color", category.color)
                    put("icon", category.icon)
                    put("updated_at", category.updatedAt)
                    put("deleted_at", category.deletedAt)
                    put("sort_index", index)
                },
                SQLiteDatabase.CONFLICT_REPLACE,
            )
        }
    }

    private fun replaceKanbanStatuses(statuses: List<TaskKanbanStatus>) {
        db.delete("metadata_kanban_statuses", null, null)
        statuses.distinctBy { it.projectId to it.id }.forEach { status ->
            db.insertWithOnConflict(
                "metadata_kanban_statuses",
                null,
                ContentValues().apply {
                    put("project_id", status.projectId)
                    put("id", status.id)
                    put("name", status.name)
                    put("color", status.color)
                    put("icon", status.icon)
                    put("is_fixed", if (status.isFixed) 1 else 0)
                    put("sort", status.sort)
                },
                SQLiteDatabase.CONFLICT_REPLACE,
            )
        }
    }

    private fun replaceFolders(folders: List<ProjectFolder>) {
        db.delete("metadata_project_folders", null, null)
        folders.distinctBy { it.id }.forEach { folder ->
            db.insertWithOnConflict(
                "metadata_project_folders",
                null,
                ContentValues().apply {
                    put("id", folder.id)
                    put("name", folder.name)
                    put("sort", folder.sort)
                    put("parent_id", folder.parentId)
                    put("icon", folder.icon)
                    put("collapsed", if (folder.collapsed) 1 else 0)
                },
                SQLiteDatabase.CONFLICT_REPLACE,
            )
        }
    }

    private fun replaceSavedFilters(filters: List<SavedTaskFilter>) {
        db.delete("metadata_saved_filters", null, null)
        filters.distinctBy { it.id }.forEachIndexed { index, filter ->
            db.insertWithOnConflict(
                "metadata_saved_filters",
                null,
                ContentValues().apply {
                    put("id", filter.id)
                    put("name", filter.name)
                    put("criteria_json", filter.criteria.toFilterJson().toString())
                    put("version", filter.version)
                    put("updated_at", filter.updatedAt)
                    put("deleted", if (filter.deleted) 1 else 0)
                    put("sort_index", index)
                },
                SQLiteDatabase.CONFLICT_REPLACE,
            )
        }
    }

    private fun readProjectTags(projectId: String): List<ProjectTag> = db.query(
        "metadata_project_tags", null, "project_id = ?", arrayOf(projectId), null, null,
        "sort_index ASC, tag_id ASC",
    ).use { cursor ->
        buildList {
            while (cursor.moveToNext()) {
                add(
                    ProjectTag(
                        id = cursor.getString(cursor.getColumnIndexOrThrow("tag_id")),
                        name = cursor.getString(cursor.getColumnIndexOrThrow("name")),
                        color = cursor.getString(cursor.getColumnIndexOrThrow("color")),
                    ),
                )
            }
        }
    }

    private fun Cursor.toProject() = TaskProject(
        id = getString(getColumnIndexOrThrow("id")),
        name = getString(getColumnIndexOrThrow("name")),
        color = getString(getColumnIndexOrThrow("color")),
        sort = getInt(getColumnIndexOrThrow("sort")),
        folderId = getString(getColumnIndexOrThrow("folder_id")),
        modifiedAt = getLong(getColumnIndexOrThrow("modified_at")),
        archived = getInt(getColumnIndexOrThrow("archived")) != 0,
    )

    private fun Cursor.toCategory() = TaskCategory(
        id = getString(getColumnIndexOrThrow("id")),
        name = getString(getColumnIndexOrThrow("name")),
        color = getString(getColumnIndexOrThrow("color")),
        icon = getString(getColumnIndexOrThrow("icon")),
        updatedAt = getLong(getColumnIndexOrThrow("updated_at")),
        deletedAt = getColumnIndexOrThrow("deleted_at").let { if (isNull(it)) null else getLong(it) },
    )

    private fun Cursor.toKanbanStatus() = TaskKanbanStatus(
        id = getString(getColumnIndexOrThrow("id")),
        name = getString(getColumnIndexOrThrow("name")),
        color = getString(getColumnIndexOrThrow("color")),
        icon = getString(getColumnIndexOrThrow("icon")),
        isFixed = getInt(getColumnIndexOrThrow("is_fixed")) != 0,
        sort = getInt(getColumnIndexOrThrow("sort")),
        projectId = getString(getColumnIndexOrThrow("project_id")),
    )

    private fun Cursor.toFolder() = ProjectFolder(
        id = getString(getColumnIndexOrThrow("id")),
        name = getString(getColumnIndexOrThrow("name")),
        sort = getInt(getColumnIndexOrThrow("sort")),
        parentId = getString(getColumnIndexOrThrow("parent_id")),
        icon = getString(getColumnIndexOrThrow("icon")),
        collapsed = getInt(getColumnIndexOrThrow("collapsed")) != 0,
    )

    private fun Cursor.toSavedFilter(): SavedTaskFilter {
        val criteriaJson = getString(getColumnIndexOrThrow("criteria_json"))
        val criteria = if (criteriaJson.isBlank()) {
            TaskFilterCriteria()
        } else {
            runCatching { parseTaskFilterCriteria(JSONObject(criteriaJson)) }.getOrDefault(TaskFilterCriteria())
        }
        return SavedTaskFilter(
            id = getString(getColumnIndexOrThrow("id")),
            name = getString(getColumnIndexOrThrow("name")),
            criteria = criteria,
            updatedAt = getLong(getColumnIndexOrThrow("updated_at")),
            version = getLong(getColumnIndexOrThrow("version")),
            deleted = getInt(getColumnIndexOrThrow("deleted")) != 0,
        )
    }

    private fun flag(key: String): Boolean = state(key) == "1"

    private fun setFlag(key: String, value: Boolean) {
        putState(key, if (value) "1" else "0")
    }

    private fun state(key: String): String? = db.query(
        "metadata_state", arrayOf("value"), "key = ?", arrayOf(key), null, null, null,
    ).use { cursor -> if (cursor.moveToFirst()) cursor.getString(0) else null }

    private fun putState(key: String, value: String) {
        db.insertWithOnConflict(
            "metadata_state",
            null,
            ContentValues().apply {
                put("key", key)
                put("value", value)
            },
            SQLiteDatabase.CONFLICT_REPLACE,
        )
    }

    private fun encodeKeys(keys: Set<String>): String = JSONArray().apply {
        keys.filter(String::isNotBlank).sorted().forEach(::put)
    }.toString()

    private inline fun <T> inTransaction(block: () -> T): T {
        // Join the caller's transaction when nesting; SQLite has no savepoints here and the outer
        // transaction owns success/failure.
        if (db.inTransaction()) return block()
        db.beginTransaction()
        try {
            return block().also { db.setTransactionSuccessful() }
        } finally {
            db.endTransaction()
        }
    }

    companion object {
        fun createTables(db: SQLiteDatabase) {
            db.execSQL(
                """CREATE TABLE IF NOT EXISTS metadata_projects (
                    id TEXT PRIMARY KEY NOT NULL,
                    name TEXT NOT NULL,
                    color TEXT NOT NULL,
                    sort INTEGER NOT NULL DEFAULT 0,
                    folder_id TEXT NOT NULL DEFAULT '',
                    modified_at INTEGER NOT NULL DEFAULT 0,
                    archived INTEGER NOT NULL DEFAULT 0
                )""".trimIndent(),
            )
            db.execSQL(
                """CREATE TABLE IF NOT EXISTS metadata_project_tags (
                    project_id TEXT NOT NULL,
                    tag_id TEXT NOT NULL,
                    name TEXT NOT NULL,
                    color TEXT NOT NULL,
                    sort_index INTEGER NOT NULL DEFAULT 0,
                    PRIMARY KEY(project_id, tag_id)
                )""".trimIndent(),
            )
            db.execSQL(
                """CREATE TABLE IF NOT EXISTS metadata_categories (
                    id TEXT PRIMARY KEY NOT NULL,
                    name TEXT NOT NULL,
                    color TEXT NOT NULL,
                    icon TEXT NOT NULL DEFAULT '',
                    updated_at INTEGER NOT NULL DEFAULT 0,
                    deleted_at INTEGER,
                    sort_index INTEGER NOT NULL DEFAULT 0
                )""".trimIndent(),
            )
            db.execSQL(
                """CREATE TABLE IF NOT EXISTS metadata_kanban_statuses (
                    project_id TEXT NOT NULL DEFAULT '',
                    id TEXT NOT NULL,
                    name TEXT NOT NULL,
                    color TEXT NOT NULL,
                    icon TEXT NOT NULL DEFAULT '',
                    is_fixed INTEGER NOT NULL DEFAULT 0,
                    sort INTEGER NOT NULL DEFAULT 0,
                    PRIMARY KEY(project_id, id)
                )""".trimIndent(),
            )
            db.execSQL(
                """CREATE TABLE IF NOT EXISTS metadata_project_folders (
                    id TEXT PRIMARY KEY NOT NULL,
                    name TEXT NOT NULL,
                    sort INTEGER NOT NULL DEFAULT 0,
                    parent_id TEXT NOT NULL DEFAULT '',
                    icon TEXT NOT NULL DEFAULT '📂',
                    collapsed INTEGER NOT NULL DEFAULT 0
                )""".trimIndent(),
            )
            db.execSQL(
                """CREATE TABLE IF NOT EXISTS metadata_saved_filters (
                    id TEXT PRIMARY KEY NOT NULL,
                    name TEXT NOT NULL,
                    criteria_json TEXT NOT NULL DEFAULT '',
                    version INTEGER NOT NULL DEFAULT 1,
                    updated_at INTEGER NOT NULL DEFAULT 0,
                    deleted INTEGER NOT NULL DEFAULT 0,
                    sort_index INTEGER NOT NULL DEFAULT 0
                )""".trimIndent(),
            )
            db.execSQL(
                """CREATE TABLE IF NOT EXISTS metadata_state (
                    key TEXT PRIMARY KEY NOT NULL,
                    value TEXT NOT NULL DEFAULT ''
                )""".trimIndent(),
            )
        }
    }
}
