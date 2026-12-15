// Authoritative Android task store (SQLiteOpenHelper, schema 22). onUpgrade replays every step
// below the current version because installs can skip releases; steps are additive and backfills
// are best-effort, so a failed upgrade simply runs again.
// Rows keep both the legacy S3 fields (remoteJson/baselineJson) and the HTTP fields
// (httpRemoteJson/httpConflict*). Outbox staging and Agent-operation records each run in their own
// transaction guarded by row-revision checks.
// Harmony counterpart: harmony/entry/src/main/ets/data/TaskRepository.ets.
package com.qinghui.tasks.data

import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import org.json.JSONObject

class TaskDatabase(
    context: Context,
    databaseName: String = "qinghui_tasks.db",
) : SQLiteOpenHelper(context, databaseName, null, 22) {
    private val appContext = context.applicationContext

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(
            """CREATE TABLE tasks (
                id TEXT PRIMARY KEY NOT NULL,
                title TEXT NOT NULL,
                note TEXT NOT NULL DEFAULT '',
                checklist_items_json TEXT NOT NULL DEFAULT '',
                tag_ids_json TEXT NOT NULL DEFAULT '',
                due_date TEXT NOT NULL DEFAULT '',
                deadline_date TEXT NOT NULL DEFAULT '',
                due_time TEXT NOT NULL DEFAULT '',
                end_date TEXT NOT NULL DEFAULT '',
                end_time TEXT NOT NULL DEFAULT '',
                timezone TEXT NOT NULL DEFAULT '',
                all_day INTEGER NOT NULL DEFAULT -1,
                url TEXT NOT NULL DEFAULT '',
                reminder_times_json TEXT NOT NULL DEFAULT '',
                repeat_json TEXT NOT NULL DEFAULT '',
                priority TEXT NOT NULL DEFAULT 'none',
                kanban_status TEXT NOT NULL DEFAULT '',
                category_id TEXT NOT NULL DEFAULT 'life',
                project_id TEXT NOT NULL DEFAULT 'inbox',
                parent_id TEXT,
                completed INTEGER NOT NULL DEFAULT 0,
                completed_at INTEGER,
                pinned INTEGER NOT NULL DEFAULT 0,
                sort_order INTEGER NOT NULL DEFAULT 0,
                created_at TEXT NOT NULL,
                updated_at INTEGER NOT NULL,
                dirty INTEGER NOT NULL DEFAULT 1,
                deleted INTEGER NOT NULL DEFAULT 0,
                deleted_at INTEGER,
                purged_at INTEGER,
                restore_pending INTEGER NOT NULL DEFAULT 0,
                conflict_remote_json TEXT NOT NULL DEFAULT '',
                conflict_remote_deleted INTEGER NOT NULL DEFAULT 0,
                remote_json TEXT NOT NULL DEFAULT '',
                baseline_json TEXT NOT NULL DEFAULT '',
                server_version INTEGER NOT NULL DEFAULT 0,
                server_revision INTEGER NOT NULL DEFAULT 0,
                updated_by TEXT NOT NULL DEFAULT '',
                local_version INTEGER NOT NULL DEFAULT 0,
                http_remote_json TEXT NOT NULL DEFAULT '',
                http_conflict_remote_json TEXT NOT NULL DEFAULT '',
                http_conflict_remote_deleted INTEGER NOT NULL DEFAULT 0
            )""".trimIndent()
        )
        db.execSQL("CREATE INDEX tasks_due_date_idx ON tasks(due_date, due_time)")
        db.execSQL("CREATE INDEX tasks_dirty_idx ON tasks(dirty)")
        OrganizerStore.createTables(db)
        createTaskOutbox(db)
        createAgentOperations(db)
        SqliteMetadataDao.createTables(db)
        MetadataBootstrap.initialize(SqliteMetadataDao(db)) { AndroidMetadataPreferences.read(appContext) }
    }

    // Migrations are ordered and never destructive. Backfills parse stored remote/baseline JSON
    // leniently because that JSON predates the columns being added; missing values stay default.
    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        if (oldVersion < 2) {
            db.execSQL("ALTER TABLE tasks ADD COLUMN deleted INTEGER NOT NULL DEFAULT 0")
        }
        if (oldVersion < 3) {
            db.execSQL("ALTER TABLE tasks ADD COLUMN conflict_remote_json TEXT NOT NULL DEFAULT ''")
            db.execSQL("ALTER TABLE tasks ADD COLUMN conflict_remote_deleted INTEGER NOT NULL DEFAULT 0")
        }
        if (oldVersion < 4) {
            db.execSQL("ALTER TABLE tasks ADD COLUMN reminder_times_json TEXT NOT NULL DEFAULT ''")
            val reminderUpdates = buildList {
                db.rawQuery("SELECT id, remote_json, baseline_json FROM tasks", null).use { cursor ->
                    while (cursor.moveToNext()) {
                        val remoteJson = cursor.getString(1).orEmpty()
                        val baselineJson = cursor.getString(2).orEmpty()
                        val remote = runCatching { JSONObject(remoteJson) }
                            .getOrElse { runCatching { JSONObject(baselineJson) }.getOrDefault(JSONObject()) }
                        val reminders = remote.optJSONArray("reminderTimes")
                        if (reminders != null && reminders.length() > 0) {
                            add(cursor.getString(0) to reminders.toString())
                        }
                    }
                }
            }
            reminderUpdates.forEach { (id, reminders) ->
                db.execSQL(
                    "UPDATE tasks SET reminder_times_json = ? WHERE id = ?",
                    arrayOf(reminders, id),
                )
            }
        }
        if (oldVersion < 5) {
            db.execSQL("ALTER TABLE tasks ADD COLUMN repeat_json TEXT NOT NULL DEFAULT ''")
            val repeatUpdates = buildList {
                db.rawQuery("SELECT id, remote_json, baseline_json FROM tasks", null).use { cursor ->
                    while (cursor.moveToNext()) {
                        val remoteJson = cursor.getString(1).orEmpty()
                        val baselineJson = cursor.getString(2).orEmpty()
                        val remote = runCatching { JSONObject(remoteJson) }
                            .getOrElse { runCatching { JSONObject(baselineJson) }.getOrDefault(JSONObject()) }
                        val repeat = remote.optJSONObject("repeat")
                        if (repeat != null) add(cursor.getString(0) to repeat.toString())
                    }
                }
            }
            repeatUpdates.forEach { (id, repeat) ->
                db.execSQL("UPDATE tasks SET repeat_json = ? WHERE id = ?", arrayOf(repeat, id))
            }
        }
        if (oldVersion < 6) {
            db.execSQL("ALTER TABLE tasks ADD COLUMN parent_id TEXT")
            val parentUpdates = buildList {
                db.rawQuery("SELECT id, remote_json, baseline_json FROM tasks", null).use { cursor ->
                    while (cursor.moveToNext()) {
                        val remoteJson = cursor.getString(1).orEmpty()
                        val baselineJson = cursor.getString(2).orEmpty()
                        val remote = runCatching { JSONObject(remoteJson) }
                            .getOrElse { runCatching { JSONObject(baselineJson) }.getOrDefault(JSONObject()) }
                        val parentId = remote.optString("parentId").takeIf { it.isNotBlank() && it != "null" }
                        if (parentId != null) add(cursor.getString(0) to parentId)
                    }
                }
            }
            parentUpdates.forEach { (id, parentId) ->
                db.execSQL("UPDATE tasks SET parent_id = ? WHERE id = ?", arrayOf(parentId, id))
            }
        }
        if (oldVersion < 7) {
            db.execSQL("ALTER TABLE tasks ADD COLUMN end_date TEXT NOT NULL DEFAULT ''")
            db.execSQL("ALTER TABLE tasks ADD COLUMN end_time TEXT NOT NULL DEFAULT ''")
            db.execSQL("ALTER TABLE tasks ADD COLUMN url TEXT NOT NULL DEFAULT ''")
            val scheduleUpdates = buildList {
                db.rawQuery("SELECT id, remote_json, baseline_json FROM tasks", null).use { cursor ->
                    while (cursor.moveToNext()) {
                        val remote = runCatching { JSONObject(cursor.getString(1).orEmpty()) }.getOrElse { JSONObject() }
                        val baseline = runCatching { JSONObject(cursor.getString(2).orEmpty()) }.getOrElse { JSONObject() }
                        fun stringField(key: String): String = when {
                            remote.has(key) -> remote.optString(key, "").takeUnless { it == "null" }.orEmpty()
                            baseline.has(key) -> baseline.optString(key, "").takeUnless { it == "null" }.orEmpty()
                            else -> ""
                        }
                        val endDate = stringField("endDate")
                        val endTime = stringField("endTime")
                        val url = stringField("url")
                        if (endDate.isNotBlank() || endTime.isNotBlank() || url.isNotBlank()) {
                            add(arrayOf(cursor.getString(0), endDate, endTime, url))
                        }
                    }
                }
            }
            scheduleUpdates.forEach { values ->
                db.execSQL(
                    "UPDATE tasks SET end_date = ?, end_time = ?, url = ? WHERE id = ?",
                    arrayOf(values[1], values[2], values[3], values[0]),
                )
            }
        }
        if (oldVersion < 8) {
            db.execSQL("ALTER TABLE tasks ADD COLUMN kanban_status TEXT NOT NULL DEFAULT ''")
            val statusUpdates = buildList {
                db.rawQuery("SELECT id, remote_json, baseline_json FROM tasks", null).use { cursor ->
                    while (cursor.moveToNext()) {
                        val remote = runCatching { JSONObject(cursor.getString(1).orEmpty()) }.getOrElse { JSONObject() }
                        val baseline = runCatching { JSONObject(cursor.getString(2).orEmpty()) }.getOrElse { JSONObject() }
                        val status = when {
                            remote.has("kanbanStatus") -> remote.optString("kanbanStatus", "").takeUnless { it == "null" }.orEmpty()
                            baseline.has("kanbanStatus") -> baseline.optString("kanbanStatus", "").takeUnless { it == "null" }.orEmpty()
                            else -> ""
                        }
                        if (status.isNotBlank()) add(cursor.getString(0) to status)
                    }
                }
            }
            statusUpdates.forEach { (id, status) ->
                db.execSQL("UPDATE tasks SET kanban_status = ? WHERE id = ?", arrayOf(status, id))
            }
        }
        if (oldVersion < 9) {
            db.execSQL("ALTER TABLE tasks ADD COLUMN checklist_items_json TEXT NOT NULL DEFAULT ''")
            val checklistUpdates = buildList {
                db.rawQuery("SELECT id, remote_json, baseline_json FROM tasks", null).use { cursor ->
                    while (cursor.moveToNext()) {
                        val remote = runCatching { JSONObject(cursor.getString(1).orEmpty()) }.getOrElse { JSONObject() }
                        val baseline = runCatching { JSONObject(cursor.getString(2).orEmpty()) }.getOrElse { JSONObject() }
                        val items = remote.optJSONArray("checklistItems") ?: baseline.optJSONArray("checklistItems")
                        if (items != null && items.length() > 0) add(cursor.getString(0) to items.toString())
                    }
                }
            }
            checklistUpdates.forEach { (id, items) ->
                db.execSQL("UPDATE tasks SET checklist_items_json = ? WHERE id = ?", arrayOf(items, id))
            }
        }
        if (oldVersion < 10) {
            db.execSQL("ALTER TABLE tasks ADD COLUMN tag_ids_json TEXT NOT NULL DEFAULT ''")
            val tagUpdates = buildList {
                db.rawQuery("SELECT id, remote_json, baseline_json FROM tasks", null).use { cursor ->
                    while (cursor.moveToNext()) {
                        val remote = runCatching { JSONObject(cursor.getString(1).orEmpty()) }.getOrElse { JSONObject() }
                        val baseline = runCatching { JSONObject(cursor.getString(2).orEmpty()) }.getOrElse { JSONObject() }
                        val tags = remote.optJSONArray("tagIds") ?: baseline.optJSONArray("tagIds")
                        if (tags != null && tags.length() > 0) add(cursor.getString(0) to tags.toString())
                    }
                }
            }
            tagUpdates.forEach { (id, tags) ->
                db.execSQL("UPDATE tasks SET tag_ids_json = ? WHERE id = ?", arrayOf(tags, id))
            }
        }
        if (oldVersion < 11) {
            // HTTP bookkeeping coexists with the S3 columns: a database may have synced through S3
            // before the server account was configured, and both channels stay readable.
            db.execSQL("ALTER TABLE tasks ADD COLUMN server_version INTEGER NOT NULL DEFAULT 0")
            db.execSQL("ALTER TABLE tasks ADD COLUMN server_revision INTEGER NOT NULL DEFAULT 0")
            db.execSQL("ALTER TABLE tasks ADD COLUMN http_remote_json TEXT NOT NULL DEFAULT ''")
            db.execSQL("ALTER TABLE tasks ADD COLUMN http_conflict_remote_json TEXT NOT NULL DEFAULT ''")
            db.execSQL("ALTER TABLE tasks ADD COLUMN http_conflict_remote_deleted INTEGER NOT NULL DEFAULT 0")
        }
        if (oldVersion < 12) {
            db.execSQL("ALTER TABLE tasks ADD COLUMN pinned INTEGER NOT NULL DEFAULT 0")
        }
        if (oldVersion < 13) {
            db.execSQL("ALTER TABLE tasks ADD COLUMN sort_order INTEGER NOT NULL DEFAULT 0")
            restoreSyncedSortOrders(db)
        }
        if (oldVersion < 14) {
            db.execSQL("ALTER TABLE tasks ADD COLUMN deadline_date TEXT NOT NULL DEFAULT ''")
        }
        if (oldVersion < 15) OrganizerStore.createTables(db)
        if (oldVersion < 16) {
            db.execSQL("ALTER TABLE tasks ADD COLUMN completed_at INTEGER")
            restoreKnownCompletionTimes(db)
        }
        if (oldVersion < 17) {
            // Earlier rows had no deletion timestamp; updated_at is the best available proxy.
            // Creating the outbox here lets already-deleted rows upload without a new local edit.
            db.execSQL("ALTER TABLE tasks ADD COLUMN deleted_at INTEGER")
            db.execSQL("ALTER TABLE tasks ADD COLUMN restore_pending INTEGER NOT NULL DEFAULT 0")
            db.execSQL("UPDATE tasks SET deleted_at = updated_at WHERE deleted = 1 AND updated_at > 0")
            createTaskOutbox(db)
        }
        if (oldVersion < 18) {
            db.execSQL("ALTER TABLE tasks ADD COLUMN purged_at INTEGER")
        }
        if (oldVersion < 19) {
            createAgentOperations(db)
        }
        if (oldVersion < 20) {
            db.execSQL("ALTER TABLE tasks ADD COLUMN timezone TEXT NOT NULL DEFAULT ''")
            db.execSQL("ALTER TABLE tasks ADD COLUMN all_day INTEGER NOT NULL DEFAULT -1")
        }
        if (oldVersion < 21) {
            // Metadata tables start empty and are backfilled once from legacy SharedPreferences;
            // the migration marker makes a rerun a no-op.
            SqliteMetadataDao.createTables(db)
            MetadataBootstrap.initialize(SqliteMetadataDao(db)) { AndroidMetadataPreferences.read(appContext) }
        }
        if (oldVersion < 22) {
            // hasColumn keeps this step idempotent for databases that partially upgraded before
            // the columns landed. Seeding local_version from server_version gives imported rows a
            // baseline that echo acknowledgement can compare against.
            if (!db.hasColumn("tasks", "updated_by")) {
                db.execSQL("ALTER TABLE tasks ADD COLUMN updated_by TEXT NOT NULL DEFAULT ''")
            }
            if (!db.hasColumn("tasks", "local_version")) {
                db.execSQL("ALTER TABLE tasks ADD COLUMN local_version INTEGER NOT NULL DEFAULT 0")
            }
            db.execSQL("UPDATE tasks SET local_version = server_version WHERE local_version = 0")
        }
    }

    private fun SQLiteDatabase.hasColumn(table: String, column: String): Boolean =
        rawQuery("PRAGMA table_info($table)", null).use { cursor ->
            val nameIndex = cursor.getColumnIndexOrThrow("name")
            generateSequence { if (cursor.moveToNext()) cursor.getString(nameIndex) else null }
                .any { it == column }
        }

    internal fun organizer(): OrganizerStore = OrganizerStore(writableDatabase)

    /**
     * Metadata DAO backed by this database. The first access also finishes the legacy
     * SharedPreferences backfill if it did not run during create/upgrade.
     */
    internal fun metadata(): MetadataDao {
        val dao = SqliteMetadataDao(writableDatabase)
        MetadataBootstrap.initialize(dao) { AndroidMetadataPreferences.read(appContext) }
        return dao
    }

    /** v16 backfill: prefer the HTTP snapshot, then legacy completedTime from either channel. */
    private fun restoreKnownCompletionTimes(db: SQLiteDatabase) {
        val known = buildList {
            db.rawQuery("SELECT id, http_remote_json, remote_json, baseline_json FROM tasks WHERE completed = 1", null)
                .use { cursor ->
                    while (cursor.moveToNext()) {
                        val timestamp = taskTimestamp(readRawTaskField(cursor.getString(1), "completedAt"))
                            ?: taskTimestamp(readRawTaskField(cursor.getString(2), "completedTime"))
                            ?: taskTimestamp(readRawTaskField(cursor.getString(3), "completedTime"))
                        if (timestamp != null) add(cursor.getString(0) to timestamp)
                    }
                }
        }
        for ((id, timestamp) in known) {
            db.execSQL("UPDATE tasks SET completed_at = ? WHERE id = ?", arrayOf(timestamp, id))
        }
    }

    /** v13 backfill: only nonzero orders are trusted; 0 means unranked and keeps the SQL default. */
    private fun restoreSyncedSortOrders(db: SQLiteDatabase) {
        val knownOrders = buildList {
            db.rawQuery(
                "SELECT id, http_remote_json, remote_json, baseline_json FROM tasks " +
                    "WHERE http_remote_json != '' OR remote_json != '' OR baseline_json != ''",
                null,
            ).use { cursor ->
                while (cursor.moveToNext()) {
                    val order = parseTaskSortOrder(readRawTaskField(cursor.getString(1), "sortOrder"))
                        ?: parseTaskSortOrder(readRawTaskField(cursor.getString(2), "sort"))
                        ?: parseTaskSortOrder(readRawTaskField(cursor.getString(3), "sort"))
                    if (order != null && order != 0L) add(cursor.getString(0) to order)
                }
            }
        }
        for ((id, order) in knownOrders) {
            db.execSQL("UPDATE tasks SET sort_order = ? WHERE id = ?", arrayOf(order, id))
        }
    }

    private fun readRawTaskField(raw: String, key: String): Any? =
        if (raw.isBlank()) null else runCatching { JSONObject(raw).opt(key) }.getOrNull()

    fun all(includeDeleted: Boolean = false): List<Task> = readableDatabase.rawQuery(
        "SELECT * FROM tasks ${if (includeDeleted) "" else "WHERE deleted = 0"} ORDER BY completed ASC, pinned DESC, CASE WHEN due_date = '' AND end_date = '' THEN 1 ELSE 0 END, CASE WHEN due_date = '' THEN end_date ELSE due_date END ASC, CASE WHEN due_time = '' THEN end_time ELSE due_time END ASC, created_at DESC",
        null,
    ).use { cursor -> buildList { while (cursor.moveToNext()) add(cursor.toTask()) } }

    fun byId(id: String): Task? = findById(readableDatabase, id)

    fun agentOperation(id: String): AgentOperationRecord? = readableDatabase.query(
        "agent_operations", null, "id = ?", arrayOf(id), null, null, null,
    ).use { cursor -> if (cursor.moveToFirst()) cursor.toAgentOperation() else null }

    internal fun putAgentOperation(record: AgentOperationRecord) = transaction { db ->
        putAgentOperationRow(db, record)
    }

    internal fun insertAgentTask(task: Task): Task = transaction { db ->
        putTask(db, task)
        task
    }

    /**
     * Applies an Agent edit only when the local revision token still matches. The token is
     * [Task.updatedAt]; every local or remote write changes it, so a stale plan cannot silently
     * overwrite a newer task.
     */
    internal fun updateAgentTask(
        id: String,
        expectedVersion: Long,
        mutate: (Task) -> Task,
    ): Task? = transaction { db ->
        val current = findById(db, id) ?: return@transaction null
        if (current.deleted || current.updatedAt != expectedVersion) return@transaction null
        val requested = mutate(current)
        val next = requested.copy(
            updatedAt = maxOf(requested.updatedAt, current.updatedAt + 1),
            localVersion = current.localVersion + 1,
            dirty = true,
        )
        putTask(db, next)
        next
    }

    internal fun deleteAgentTask(id: String, expectedVersion: Long, now: Long): Task? = transaction { db ->
        val current = findById(db, id) ?: return@transaction null
        if (current.deleted) return@transaction current
        if (current.updatedAt != expectedVersion) return@transaction null
        val pendingBackup = outboxEntry(db, id) != null ||
            (current.serverVersion > 0 && !current.remoteIsDeleted()) ||
            current.baselineJson.isNotBlank()
        current.markDeleted(now, pendingBackup).copy(localVersion = current.localVersion + 1)
            .also { putTask(db, it) }
    }

    private fun putAgentOperationRow(db: SQLiteDatabase, record: AgentOperationRecord) {
        db.insertWithOnConflict(
            "agent_operations",
            null,
            ContentValues().apply {
                put("id", record.id)
                put("tool", record.tool)
                put("status", record.status)
                put("task_id", record.taskId)
                put("expected_version", record.expectedVersion)
                put("intent_json", record.intentJson)
                put("result_json", record.resultJson)
                put("error", record.error)
                put("created_at", record.createdAt)
                put("updated_at", record.updatedAt)
            },
            SQLiteDatabase.CONFLICT_REPLACE,
        )
    }

    private fun Cursor.toAgentOperation() = AgentOperationRecord(
        id = getString(getColumnIndexOrThrow("id")),
        tool = getString(getColumnIndexOrThrow("tool")),
        status = getString(getColumnIndexOrThrow("status")),
        taskId = getString(getColumnIndexOrThrow("task_id")),
        expectedVersion = getColumnIndexOrThrow("expected_version").let { if (isNull(it)) null else getLong(it) },
        intentJson = getString(getColumnIndexOrThrow("intent_json")),
        resultJson = getString(getColumnIndexOrThrow("result_json")),
        error = getString(getColumnIndexOrThrow("error")),
        createdAt = getLong(getColumnIndexOrThrow("created_at")),
        updatedAt = getLong(getColumnIndexOrThrow("updated_at")),
    )

    fun save(task: Task): Task = transaction { db ->
        val current = findById(db, task.id)
        // A dirty write always advances updatedAt/localVersion so an in-flight sync echo cannot
        // look newer. If a concurrent sync already saw a newer server version, keep it as conflict
        // evidence instead of letting the stale in-memory task erase it.
        val row = if (current == null || !task.dirty) task else {
            val version = if (current.serverVersion > task.serverVersion) current else null
            task.copy(
                updatedAt = maxOf(task.updatedAt, current.updatedAt + 1),
                localVersion = current.localVersion + 1,
                httpConflictRemoteJson = version?.httpRemoteJson ?: task.httpConflictRemoteJson,
                httpConflictRemoteDeleted = version?.remoteIsDeleted() ?: task.httpConflictRemoteDeleted,
            )
        }
        putTask(db, row)
        row
    }

    /** Commit draft-only labels in the same SQLite transaction as the new task. */
    internal fun insertWithDraftTags(task: Task, draftTags: List<ProjectTag>): Task = transaction { db ->
        check(findById(db, task.id) == null) { "任务已存在，请返回清单查看" }
        val tags = OrganizerStore(db)
        val existing = tags.rows(OrganizerKind.Tag).filter { row ->
            !row.hidden && !row.data.optBoolean("deleted") && row.data.optString("projectId") == task.projectId
        }.associate { it.label.lowercase(java.util.Locale.ROOT) to it.key.id }.toMutableMap()
        val realIds = mutableMapOf<String, String>()
        val toInsert = mutableListOf<ProjectTag>()
        for (draft in draftTags.filter { it.id in task.tagIds }) {
            val name = draft.name.lowercase(java.util.Locale.ROOT)
            realIds[draft.id] = existing.getOrPut(name) { toInsert.add(draft); draft.id }
        }
        if (toInsert.isNotEmpty()) tags.importOrEditTags(task.projectId, toInsert)
        val saved = task.copy(tagIdsJson = TaskTagIds.encode(task.tagIds.map { realIds[it] ?: it }))
        putTask(db, saved)
        saved
    }

    internal fun recentlyDeleted(): List<Task> =
        readableDatabase.query(
            "tasks",
            null,
            "deleted = 1 AND purged_at IS NULL",
            null,
            null,
            null,
            "deleted_at DESC, updated_at DESC, id",
        )
            .use { cursor -> buildList { while (cursor.moveToNext()) add(cursor.toTask()) } }

    /** Resolve current project and names in the same transaction as the label write. */
    internal fun saveManagedTag(projectId: String, tagId: String?, rawName: String): ManagedTagSave {
        val name = rawName.trim()
        require(name.isNotEmpty() && name.codePointCount(0, name.length) <= 120)
        val legacy = metadata()
        return transaction { db ->
            val organizer = OrganizerStore(db)
            val project = organizer.projectOverlay(legacy.projects()).firstOrNull { it.id == projectId }
                ?: return@transaction ManagedTagSave.Unavailable
            val existing = project.tags.firstOrNull { it.id == tagId }
            if (tagId != null && existing == null) return@transaction ManagedTagSave.Unavailable
            if (project.tags.any { it.id != tagId && it.name.equals(name, ignoreCase = true) }) {
                return@transaction ManagedTagSave.Duplicate
            }
            if (existing?.name == name) return@transaction ManagedTagSave.Unchanged
            organizer.importOrEditTags(projectId, listOf(existing?.copy(name = name) ?: ProjectTag(name = name)))
            ManagedTagSave.Saved
        }
    }

    internal fun softDelete(id: String, preserveForBackup: Boolean) = transaction { db ->
        val current = findById(db, id)?.takeUnless { it.deleted } ?: return@transaction
        val pending = outboxEntry(db, id) != null ||
            (current.serverVersion > 0 && !current.remoteIsDeleted()) ||
            current.baselineJson.isNotBlank() || preserveForBackup
        putTask(
            db,
            current.markDeleted(System.currentTimeMillis(), pending)
                .copy(localVersion = current.localVersion + 1),
        )
    }

    internal fun restore(id: String, project: TaskProject): Task = transaction { db ->
        val current = findById(db, id)?.takeIf { it.deleted && it.purgedAt == null && it.title.isNotBlank() }
            ?: error("任务已恢复或没有可还原的内容")
        current.restoreTo(project).copy(localVersion = current.localVersion + 1)
            .also { putTask(db, it) }
    }

    internal fun purgeFromTrash(ids: List<String>, now: Long): List<Task> = transaction { db ->
        ids.mapNotNull { id ->
            findById(db, id)?.takeIf { it.deleted && it.purgedAt == null }?.let { current ->
                current.markTrashPurged(now).copy(localVersion = current.localVersion + 1)
                    .also { putTask(db, it) }
            }
        }
    }

    internal fun clearTrashPurge(receipt: List<Task>, now: Long): List<Task> = transaction { db ->
        receipt.mapNotNull { purged ->
            // Only the exact committed tombstone can be undone. A different purge, a
            // restored/re-deleted task or a sync update does not belong to this snackbar.
            findById(db, purged.id)?.takeIf { it.deleted && it.purgedAt != null && it == purged }?.let { current ->
                current.clearTrashPurge(now).copy(localVersion = current.localVersion + 1)
                    .also { putTask(db, it) }
            }
        }
    }

    internal fun purgeExpiredTrash(retentionDays: Int, now: Long): Int {
        val cutoff = trashRetentionCutoff(now, retentionDays) ?: return 0
        return transaction { db ->
            val ids = db.rawQuery(
                "SELECT id FROM tasks WHERE deleted = 1 AND purged_at IS NULL " +
                    "AND COALESCE(deleted_at, updated_at, 0) <= CAST(? AS INTEGER)",
                arrayOf(cutoff.toString()),
            ).use { cursor ->
                buildList { while (cursor.moveToNext()) add(cursor.getString(0)) }
            }
            ids.forEach { id ->
                findById(db, id)?.takeIf { it.deleted && it.purgedAt == null }?.let { current ->
                    putTask(db, current.markTrashPurged(now).copy(localVersion = current.localVersion + 1))
                }
            }
            ids.size
        }
    }

    internal fun pendingHttpMutations(): List<TaskOutboxEntry> =
        readableDatabase.query("task_http_outbox", null, null, null, null, null, "rowid").use { cursor ->
            buildList { while (cursor.moveToNext()) add(TaskOutboxEntry(cursor.getString(0), cursor.getLong(1), cursor.getString(2))) }
        }

    internal fun stageHttpMutation(task: Task, command: JSONObject): TaskOutboxEntry? = transaction { db ->
        outboxEntry(db, task.id)?.let { return@transaction it }
        // Stage only the row revision that produced the command. If the row changed between read
        // and stage, return null so the next sync enqueues the newer edit.
        if (findById(db, task.id) != task) return@transaction null
        val entry = TaskOutboxEntry(task.id, task.updatedAt, command.toString())
        db.insertOrThrow("task_http_outbox", null, ContentValues().apply {
            put("task_id", entry.taskId)
            put("edited_at", entry.editedAt)
            put("command", entry.commandJson)
        })
        entry
    }

    internal fun acknowledgeHttpMutation(entry: TaskOutboxEntry, remote: Task) = transaction { db ->
        if (outboxEntry(db, entry.taskId) != entry) return@transaction
        check(remote.id == entry.taskId && remote.serverVersion > 0) { "任务同步回执与队列不匹配" }
        val current = findById(db, entry.taskId)
        if (current != null) {
            // `edited` means a local write landed while the mutation was in flight; the echo must
            // not discard it. A restore keeps the same meaning when local content has not reached
            // the server yet.
            val edited = current.updatedAt != entry.editedAt
            val hasPendingRestoreContent = entry.operation == "restore" && !current.sameRestoredContent(remote)
            val preserve = edited || remote.deleted || hasPendingRestoreContent
            val remoteKnowsPurge = runCatching {
                JSONObject(remote.httpRemoteJson).has("purgedAt")
            }.getOrDefault(false)
            // A server that predates trash purge omits purgedAt; compare only when the field
            // exists, otherwise every local purge would look like a conflict.
            val purgeDiffers = remoteKnowsPurge && current.deleted &&
                (current.purgedAt != null) != (remote.purgedAt != null)
            // Adopt the server row only when there is no local edit to protect.
            val row = when {
                !preserve -> remote
                (!current.deleted && remote.deleted && entry.operation != "delete") ||
                    ((edited || hasPendingRestoreContent) && remote.serverVersion > entry.baseVersion + 1) ->
                    current.copy(httpConflictRemoteJson = remote.httpRemoteJson, httpConflictRemoteDeleted = remote.deleted)
                else -> current.copy(
                    serverVersion = remote.serverVersion,
                    serverRevision = remote.serverRevision,
                    httpRemoteJson = remote.httpRemoteJson,
                    deletedAt = if (current.deleted) current.deletedAt ?: remote.deletedAt else null,
                    purgedAt = if (current.deleted) current.purgedAt else null,
                    dirty = purgeDiffers || !current.deleted || !remote.deleted,
                    restorePending = !current.deleted && remote.deleted,
                    httpConflictRemoteJson = "",
                    httpConflictRemoteDeleted = false,
                )
            }
            putTask(db, row)
        }
        db.delete("task_http_outbox", "task_id = ?", arrayOf(entry.taskId))
    }

    internal fun rejectHttpMutation(entry: TaskOutboxEntry, remoteJson: String, remoteDeleted: Boolean) = transaction { db ->
        if (outboxEntry(db, entry.taskId) != entry) return@transaction
        findById(db, entry.taskId)?.let { current ->
            putTask(db, current.copy(httpConflictRemoteJson = remoteJson, httpConflictRemoteDeleted = remoteDeleted))
        }
        db.delete("task_http_outbox", "task_id = ?", arrayOf(entry.taskId))
    }

    internal fun discardHttpMutation(entry: TaskOutboxEntry) = transaction { db ->
        if (outboxEntry(db, entry.taskId) == entry) {
            db.delete("task_http_outbox", "task_id = ?", arrayOf(entry.taskId))
        }
    }

    /** The server confirmed the task was permanently deleted, so a queued restore can never succeed. */
    internal fun purgeAfterServerRejection(entry: TaskOutboxEntry, now: Long) = transaction { db ->
        if (outboxEntry(db, entry.taskId) == entry) {
            db.delete("task_http_outbox", "task_id = ?", arrayOf(entry.taskId))
        }
        findById(db, entry.taskId)?.let { current ->
            putTask(db, current.copy(
                deleted = true,
                deletedAt = current.deletedAt ?: now,
                purgedAt = now,
                restorePending = false,
                dirty = false,
                httpConflictRemoteJson = "",
                httpConflictRemoteDeleted = false,
            ))
        }
    }

    private fun outboxEntry(db: SQLiteDatabase, id: String): TaskOutboxEntry? =
        db.query("task_http_outbox", null, "task_id = ?", arrayOf(id), null, null, null).use { cursor ->
            if (cursor.moveToFirst()) TaskOutboxEntry(id, cursor.getLong(1), cursor.getString(2)) else null
        }

    private fun putTask(db: SQLiteDatabase, task: Task) {
        db.insertWithOnConflict("tasks", null, task.toValues(), SQLiteDatabase.CONFLICT_REPLACE).also {
            check(it != -1L) { "保存任务失败，请重试" }
        }
    }

    private inline fun <T> transaction(block: (SQLiteDatabase) -> T): T {
        val db = writableDatabase
        db.beginTransaction()
        try {
            return block(db).also { db.setTransactionSuccessful() }
        } finally {
            db.endTransaction()
        }
    }

    // Dirty incoming rows keep the local edit counter monotonic; clean rows are trusted as remote
    // snapshots and replace the stored row.
    fun upsertAll(tasks: List<Task>) {
        writableDatabase.beginTransaction()
        try {
            tasks.forEach { task ->
                val current = findById(writableDatabase, task.id)
                val row = if (current != null && task.dirty) {
                    task.copy(localVersion = current.localVersion + 1)
                } else {
                    task
                }
                writableDatabase.insertWithOnConflict(
                    "tasks", null, row.toValues(), SQLiteDatabase.CONFLICT_REPLACE,
                )
            }
            writableDatabase.setTransactionSuccessful()
        } finally {
            writableDatabase.endTransaction()
        }
    }

    internal fun editTaskRows(
        ids: Set<String>,
        plan: (List<Task>) -> TaskEditBatch,
    ): TaskEditBatch = editTaskRows(
        load = { db ->
            ids.chunked(400).flatMap { chunk ->
                val placeholders = chunk.joinToString(",") { "?" }
                db.query("tasks", null, "id IN ($placeholders)", chunk.toTypedArray(), null, null, null)
                    .use { cursor -> buildList { while (cursor.moveToNext()) add(cursor.toTask()) } }
            }
        },
        plan = plan,
    )

    internal fun editProjectTasks(
        projectId: String,
        plan: (List<Task>) -> TaskEditBatch,
    ): TaskEditBatch = editTaskRows(
        load = { db ->
            db.query("tasks", null, "project_id = ? AND deleted = 0", arrayOf(projectId), null, null, null)
                .use { cursor -> buildList { while (cursor.moveToNext()) add(cursor.toTask()) } }
        },
        plan = plan,
    )

    private fun editTaskRows(
        load: (SQLiteDatabase) -> List<Task>,
        plan: (List<Task>) -> TaskEditBatch,
    ): TaskEditBatch {
        val db = writableDatabase
        db.beginTransaction()
        try {
            val batch = plan(load(db))
            val now = System.currentTimeMillis()
            val edits = batch.edits.map { (before, after) ->
                val updated = after.copy(
                    updatedAt = maxOf(now, before.updatedAt + 1),
                    localVersion = before.localVersion + 1,
                    dirty = true,
                )
                check(db.update("tasks", updated.toValues(), "id = ?", arrayOf(updated.id)) == 1) {
                    "保存任务失败，请重试"
                }
                TaskRowEdit(before, updated)
            }
            db.setTransactionSuccessful()
            return batch.copy(edits = edits)
        } finally {
            db.endTransaction()
        }
    }

    internal fun activeProjectTasks(projectId: String): List<Task> =
        readableDatabase.query("tasks", null, "project_id = ? AND deleted = 0", arrayOf(projectId), null, null,
            "sort_order, created_at, id").use { cursor -> buildList { while (cursor.moveToNext()) add(cursor.toTask()) } }

    // Reusing an existing project id only succeeds when the name matches; otherwise template
    // application aborts so two different lists never merge silently.
    internal fun insertTemplateProject(projectId: String, name: String, tasks: List<Task>): List<Task> {
        val db = writableDatabase
        db.beginTransaction()
        try {
            val store = OrganizerStore(db)
            val key = OrganizerKey(OrganizerKind.Project, projectId)
            val existing = store.row(key)
            val created = if (existing == null) {
                store.edit(key, organizerName(name))
                tasks.forEach { db.insertOrThrow("tasks", null, it.toValues()) }
                tasks
            } else {
                require(existing.label == name) { "清单已存在，请重新套用模板" }
                activeProjectTasks(projectId)
            }
            db.setTransactionSuccessful()
            return created
        } finally {
            db.endTransaction()
        }
    }

    /** Keep existing tasks (including tombstones); commit all imported domains together. */
    internal fun restoreBackup(payload: TaskBackupPayload): TaskBackupRestoreResult {
        val db = writableDatabase
        val metadata = metadata()
        val organizer = OrganizerStore(db)
        db.beginTransaction()
        try {
            val existingIds = db.query("tasks", arrayOf("id"), null, null, null, null, null).use { cursor ->
                buildSet { while (cursor.moveToNext()) add(cursor.getString(0)) }
            }
            val imported = payload.tasks.filterNot { it.id in existingIds }.map { task ->
                // The imported row is a new local edit, not an identity from another account.
                task.copy(
                    dirty = !task.deleted, serverVersion = 0, serverRevision = 0, restorePending = false,
                    httpRemoteJson = "", httpConflictRemoteJson = "", httpConflictRemoteDeleted = false,
                ).also { row ->
                    check(db.insertOrThrow("tasks", null, row.toValues()) != -1L) { "任务导入失败" }
                }
            }
            return mergeBackupMetadata(payload, imported, metadata, organizer)
                .also { db.setTransactionSuccessful() }
        } finally {
            db.endTransaction()
        }
    }

    // Compare-and-set per row: only rows still equal to the snapshot observed by the sync caller
    // are written, so a concurrent local edit is never clobbered by an older pull result.
    fun applySyncResult(
        rows: List<Task>,
        observedLocal: List<Task>,
        deleteIds: Set<String>,
        requireCompletePage: Boolean = false,
    ) {
        val observedById = observedLocal.associateBy { it.id }
        writableDatabase.beginTransaction()
        try {
            rows.forEach { row ->
                val observed = observedById[row.id]
                val current = findById(writableDatabase, row.id)
                if (current != observed) {
                    // HTTP advances one cursor for the entire page. Roll back on a lost CAS
                    // so replay can resolve the edit. S3 still merges independent rows.
                    check(!requireCompletePage) { "任务正在更新，请稍后同步。" }
                    return@forEach
                }
                putTask(writableDatabase, row)
            }
            deleteIds.forEach { id ->
                val observed = observedById[id] ?: return@forEach
                if (findById(writableDatabase, id) == observed && (!observed.deleted || observed.dirty)) {
                    val deleted = observed.markDeleted(System.currentTimeMillis(), pending = false)
                    putTask(writableDatabase, deleted.copy(baselineJson = ""))
                }
            }
            writableDatabase.setTransactionSuccessful()
        } finally {
            writableDatabase.endTransaction()
        }
    }

    fun delete(id: String) {
        writableDatabase.delete("tasks", "id = ?", arrayOf(id))
    }

    private fun Task.toValues() = ContentValues().apply {
        put("id", id)
        put("title", title)
        put("note", note)
        put("checklist_items_json", checklistItemsJson)
        put("tag_ids_json", tagIdsJson)
        put("due_date", dueDate)
        put("deadline_date", deadlineDate)
        put("due_time", dueTime)
        put("end_date", endDate)
        put("end_time", endTime)
        put("timezone", timezone)
        put("all_day", if (allDay) 1 else 0)
        put("url", url)
        put("reminder_times_json", reminderTimesJson)
        put("repeat_json", repeatJson)
        put("priority", priority.wireValue)
        put("kanban_status", kanbanStatus)
        put("category_id", categoryId)
        put("project_id", projectId)
        put("parent_id", parentId)
        put("completed", if (completed) 1 else 0)
        put("completed_at", completedAt)
        put("pinned", if (pinned) 1 else 0)
        put("sort_order", sortOrder)
        put("created_at", createdAt)
        put("updated_at", updatedAt)
        put("dirty", if (dirty) 1 else 0)
        put("deleted", if (deleted) 1 else 0)
        put("deleted_at", deletedAt)
        put("purged_at", purgedAt)
        put("restore_pending", restorePending)
        put("conflict_remote_json", conflictRemoteJson)
        put("conflict_remote_deleted", if (conflictRemoteDeleted) 1 else 0)
        put("remote_json", remoteJson)
        put("baseline_json", baselineJson)
        put("server_version", serverVersion)
        put("server_revision", serverRevision)
        put("updated_by", updatedBy)
        put("local_version", localVersion)
        put("http_remote_json", httpRemoteJson)
        put("http_conflict_remote_json", httpConflictRemoteJson)
        put("http_conflict_remote_deleted", if (httpConflictRemoteDeleted) 1 else 0)
    }

    private fun Cursor.toTask() = Task(
        id = getString(getColumnIndexOrThrow("id")),
        title = getString(getColumnIndexOrThrow("title")),
        note = getString(getColumnIndexOrThrow("note")),
        checklistItemsJson = getString(getColumnIndexOrThrow("checklist_items_json")),
        tagIdsJson = getString(getColumnIndexOrThrow("tag_ids_json")),
        dueDate = getString(getColumnIndexOrThrow("due_date")),
        deadlineDate = getString(getColumnIndexOrThrow("deadline_date")),
        dueTime = getString(getColumnIndexOrThrow("due_time")),
        endDate = getString(getColumnIndexOrThrow("end_date")),
        endTime = getString(getColumnIndexOrThrow("end_time")),
        timezone = getString(getColumnIndexOrThrow("timezone")),
        allDay = readAllDay(getColumnIndexOrThrow("all_day")),
        url = getString(getColumnIndexOrThrow("url")),
        reminderTimesJson = getString(getColumnIndexOrThrow("reminder_times_json")),
        repeatJson = getString(getColumnIndexOrThrow("repeat_json")),
        priority = TaskPriority.fromWire(getString(getColumnIndexOrThrow("priority"))),
        kanbanStatus = getString(getColumnIndexOrThrow("kanban_status")),
        categoryId = getString(getColumnIndexOrThrow("category_id")),
        projectId = getString(getColumnIndexOrThrow("project_id")),
        parentId = getString(getColumnIndexOrThrow("parent_id")),
        completed = getInt(getColumnIndexOrThrow("completed")) != 0,
        completedAt = getColumnIndexOrThrow("completed_at").let { if (isNull(it)) null else getLong(it) },
        pinned = getInt(getColumnIndexOrThrow("pinned")) != 0,
        sortOrder = getLong(getColumnIndexOrThrow("sort_order")),
        createdAt = getString(getColumnIndexOrThrow("created_at")),
        updatedAt = getLong(getColumnIndexOrThrow("updated_at")),
        dirty = getInt(getColumnIndexOrThrow("dirty")) != 0,
        deleted = getInt(getColumnIndexOrThrow("deleted")) != 0,
        deletedAt = getColumnIndexOrThrow("deleted_at").let { if (isNull(it)) null else getLong(it) },
        purgedAt = getColumnIndexOrThrow("purged_at").let { if (isNull(it)) null else getLong(it) },
        restorePending = getInt(getColumnIndexOrThrow("restore_pending")) != 0,
        conflictRemoteJson = getString(getColumnIndexOrThrow("conflict_remote_json")),
        conflictRemoteDeleted = getInt(getColumnIndexOrThrow("conflict_remote_deleted")) != 0,
        remoteJson = getString(getColumnIndexOrThrow("remote_json")),
        baselineJson = getString(getColumnIndexOrThrow("baseline_json")),
        serverVersion = getLong(getColumnIndexOrThrow("server_version")),
        serverRevision = getLong(getColumnIndexOrThrow("server_revision")),
        updatedBy = getString(getColumnIndexOrThrow("updated_by")),
        localVersion = getLong(getColumnIndexOrThrow("local_version")),
        httpRemoteJson = getString(getColumnIndexOrThrow("http_remote_json")),
        httpConflictRemoteJson = getString(getColumnIndexOrThrow("http_conflict_remote_json")),
        httpConflictRemoteDeleted = getInt(getColumnIndexOrThrow("http_conflict_remote_deleted")) != 0,
    )

    private fun Cursor.readAllDay(index: Int): Boolean {
        // -1 marks rows written before all_day existed; infer from whether a clock time is present.
        val stored = getInt(index)
        if (stored >= 0) return stored != 0
        return getString(getColumnIndexOrThrow("due_time")).isBlank() &&
            getString(getColumnIndexOrThrow("end_time")).isBlank()
    }

    private fun findById(db: SQLiteDatabase, id: String): Task? = db.query(
        "tasks", null, "id = ?", arrayOf(id), null, null, null,
    ).use { cursor -> if (cursor.moveToFirst()) cursor.toTask() else null }
}
