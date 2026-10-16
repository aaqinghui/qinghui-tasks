package com.qinghui.tasks.data

import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import org.json.JSONObject

class TaskDatabase(context: Context) : SQLiteOpenHelper(context, "qinghui_tasks.db", null, 6) {
    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(
            """CREATE TABLE tasks (
                id TEXT PRIMARY KEY NOT NULL,
                title TEXT NOT NULL,
                note TEXT NOT NULL DEFAULT '',
                due_date TEXT NOT NULL DEFAULT '',
                due_time TEXT NOT NULL DEFAULT '',
                reminder_times_json TEXT NOT NULL DEFAULT '',
                repeat_json TEXT NOT NULL DEFAULT '',
                priority TEXT NOT NULL DEFAULT 'none',
                category_id TEXT NOT NULL DEFAULT 'life',
                project_id TEXT NOT NULL DEFAULT 'inbox',
                parent_id TEXT,
                completed INTEGER NOT NULL DEFAULT 0,
                created_at TEXT NOT NULL,
                updated_at INTEGER NOT NULL,
                dirty INTEGER NOT NULL DEFAULT 1,
                deleted INTEGER NOT NULL DEFAULT 0,
                conflict_remote_json TEXT NOT NULL DEFAULT '',
                conflict_remote_deleted INTEGER NOT NULL DEFAULT 0,
                remote_json TEXT NOT NULL DEFAULT '',
                baseline_json TEXT NOT NULL DEFAULT ''
            )""".trimIndent()
        )
        db.execSQL("CREATE INDEX tasks_due_date_idx ON tasks(due_date, due_time)")
        db.execSQL("CREATE INDEX tasks_dirty_idx ON tasks(dirty)")
    }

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
    }

    fun all(includeDeleted: Boolean = false): List<Task> = readableDatabase.rawQuery(
        "SELECT * FROM tasks ${if (includeDeleted) "" else "WHERE deleted = 0"} ORDER BY completed ASC, CASE WHEN due_date = '' THEN 1 ELSE 0 END, due_date ASC, due_time ASC, created_at DESC",
        null,
    ).use { cursor -> buildList { while (cursor.moveToNext()) add(cursor.toTask()) } }

    fun byId(id: String): Task? = findById(readableDatabase, id)

    fun save(task: Task) {
        writableDatabase.insertWithOnConflict("tasks", null, task.toValues(), SQLiteDatabase.CONFLICT_REPLACE)
    }

    fun saveAll(tasks: List<Task>) {
        writableDatabase.beginTransaction()
        try {
            writableDatabase.delete("tasks", null, null)
            tasks.forEach { writableDatabase.insertWithOnConflict("tasks", null, it.toValues(), SQLiteDatabase.CONFLICT_REPLACE) }
            writableDatabase.setTransactionSuccessful()
        } finally {
            writableDatabase.endTransaction()
        }
    }

    fun insertMissing(tasks: List<Task>): Int {
        val db = writableDatabase
        var inserted = 0
        db.beginTransaction()
        try {
            tasks.forEach { task ->
                if (db.insertWithOnConflict("tasks", null, task.toValues(), SQLiteDatabase.CONFLICT_IGNORE) != -1L) {
                    inserted++
                }
            }
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
        return inserted
    }

    fun applySyncResult(rows: List<Task>, observedLocal: List<Task>, deleteIds: Set<String>) {
        val observedById = observedLocal.associateBy { it.id }
        writableDatabase.beginTransaction()
        try {
            rows.forEach { row ->
                val observed = observedById[row.id]
                val current = findById(writableDatabase, row.id)
                // Keep edits made on this device while the network sync was in flight.
                if ((observed == null && current != null) || (observed != null && current != observed)) return@forEach
                writableDatabase.insertWithOnConflict("tasks", null, row.toValues(), SQLiteDatabase.CONFLICT_REPLACE)
            }
            deleteIds.forEach { id ->
                val observed = observedById[id] ?: return@forEach
                if (findById(writableDatabase, id) == observed) {
                    writableDatabase.delete("tasks", "id = ?", arrayOf(id))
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
        put("due_date", dueDate)
        put("due_time", dueTime)
        put("reminder_times_json", reminderTimesJson)
        put("repeat_json", repeatJson)
        put("priority", priority.wireValue)
        put("category_id", categoryId)
        put("project_id", projectId)
        put("parent_id", parentId)
        put("completed", if (completed) 1 else 0)
        put("created_at", createdAt)
        put("updated_at", updatedAt)
        put("dirty", if (dirty) 1 else 0)
        put("deleted", if (deleted) 1 else 0)
        put("conflict_remote_json", conflictRemoteJson)
        put("conflict_remote_deleted", if (conflictRemoteDeleted) 1 else 0)
        put("remote_json", remoteJson)
        put("baseline_json", baselineJson)
    }

    private fun Cursor.toTask() = Task(
        id = getString(getColumnIndexOrThrow("id")),
        title = getString(getColumnIndexOrThrow("title")),
        note = getString(getColumnIndexOrThrow("note")),
        dueDate = getString(getColumnIndexOrThrow("due_date")),
        dueTime = getString(getColumnIndexOrThrow("due_time")),
        reminderTimesJson = getString(getColumnIndexOrThrow("reminder_times_json")),
        repeatJson = getString(getColumnIndexOrThrow("repeat_json")),
        priority = TaskPriority.fromWire(getString(getColumnIndexOrThrow("priority"))),
        categoryId = getString(getColumnIndexOrThrow("category_id")),
        projectId = getString(getColumnIndexOrThrow("project_id")),
        parentId = getString(getColumnIndexOrThrow("parent_id")),
        completed = getInt(getColumnIndexOrThrow("completed")) != 0,
        createdAt = getString(getColumnIndexOrThrow("created_at")),
        updatedAt = getLong(getColumnIndexOrThrow("updated_at")),
        dirty = getInt(getColumnIndexOrThrow("dirty")) != 0,
        deleted = getInt(getColumnIndexOrThrow("deleted")) != 0,
        conflictRemoteJson = getString(getColumnIndexOrThrow("conflict_remote_json")),
        conflictRemoteDeleted = getInt(getColumnIndexOrThrow("conflict_remote_deleted")) != 0,
        remoteJson = getString(getColumnIndexOrThrow("remote_json")),
        baselineJson = getString(getColumnIndexOrThrow("baseline_json")),
    )

    private fun findById(db: SQLiteDatabase, id: String): Task? = db.query(
        "tasks", null, "id = ?", arrayOf(id), null, null, null,
    ).use { cursor -> if (cursor.moveToFirst()) cursor.toTask() else null }
}
