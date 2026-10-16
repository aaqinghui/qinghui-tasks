package com.qinghui.tasks.data

import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper

class TaskDatabase(context: Context) : SQLiteOpenHelper(context, "qinghui_tasks.db", null, 1) {
    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(
            """CREATE TABLE tasks (
                id TEXT PRIMARY KEY NOT NULL,
                title TEXT NOT NULL,
                note TEXT NOT NULL DEFAULT '',
                due_date TEXT NOT NULL DEFAULT '',
                due_time TEXT NOT NULL DEFAULT '',
                priority TEXT NOT NULL DEFAULT 'none',
                category_id TEXT NOT NULL DEFAULT 'life',
                project_id TEXT NOT NULL DEFAULT 'inbox',
                completed INTEGER NOT NULL DEFAULT 0,
                created_at TEXT NOT NULL,
                updated_at INTEGER NOT NULL,
                dirty INTEGER NOT NULL DEFAULT 1,
                remote_json TEXT NOT NULL DEFAULT '',
                baseline_json TEXT NOT NULL DEFAULT ''
            )""".trimIndent()
        )
        db.execSQL("CREATE INDEX tasks_due_date_idx ON tasks(due_date, due_time)")
        db.execSQL("CREATE INDEX tasks_dirty_idx ON tasks(dirty)")
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) = Unit

    fun all(): List<Task> = readableDatabase.rawQuery(
        "SELECT * FROM tasks ORDER BY completed ASC, CASE WHEN due_date = '' THEN 1 ELSE 0 END, due_date ASC, due_time ASC, created_at DESC",
        null,
    ).use { cursor -> buildList { while (cursor.moveToNext()) add(cursor.toTask()) } }

    fun save(task: Task) {
        writableDatabase.insertWithOnConflict("tasks", null, task.toValues(), SQLiteDatabase.CONFLICT_REPLACE)
    }

    fun saveAll(tasks: List<Task>) {
        writableDatabase.beginTransaction()
        try {
            tasks.forEach { writableDatabase.insertWithOnConflict("tasks", null, it.toValues(), SQLiteDatabase.CONFLICT_REPLACE) }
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
        put("priority", priority.wireValue)
        put("category_id", categoryId)
        put("project_id", projectId)
        put("completed", if (completed) 1 else 0)
        put("created_at", createdAt)
        put("updated_at", updatedAt)
        put("dirty", if (dirty) 1 else 0)
        put("remote_json", remoteJson)
        put("baseline_json", baselineJson)
    }

    private fun Cursor.toTask() = Task(
        id = getString(getColumnIndexOrThrow("id")),
        title = getString(getColumnIndexOrThrow("title")),
        note = getString(getColumnIndexOrThrow("note")),
        dueDate = getString(getColumnIndexOrThrow("due_date")),
        dueTime = getString(getColumnIndexOrThrow("due_time")),
        priority = TaskPriority.fromWire(getString(getColumnIndexOrThrow("priority"))),
        categoryId = getString(getColumnIndexOrThrow("category_id")),
        projectId = getString(getColumnIndexOrThrow("project_id")),
        completed = getInt(getColumnIndexOrThrow("completed")) != 0,
        createdAt = getString(getColumnIndexOrThrow("created_at")),
        updatedAt = getLong(getColumnIndexOrThrow("updated_at")),
        dirty = getInt(getColumnIndexOrThrow("dirty")) != 0,
        remoteJson = getString(getColumnIndexOrThrow("remote_json")),
        baselineJson = getString(getColumnIndexOrThrow("baseline_json")),
    )
}
