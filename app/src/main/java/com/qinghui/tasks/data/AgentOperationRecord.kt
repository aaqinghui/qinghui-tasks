package com.qinghui.tasks.data

import android.database.sqlite.SQLiteDatabase

/**
 * Durable intent/result record for one Agent tool call.
 *
 * The record is keyed by the model-supplied operation id. A pending record is written before
 * the business mutation; a done record is written after it. Replaying a done operation returns
 * its stored result instead of touching the task again.
 */
data class AgentOperationRecord(
    val id: String,
    val tool: String,
    val status: String,
    val taskId: String = "",
    val expectedVersion: Long? = null,
    val intentJson: String = "",
    val resultJson: String = "",
    val error: String = "",
    val createdAt: Long = System.currentTimeMillis(),
    val updatedAt: Long = System.currentTimeMillis(),
) {
    companion object {
        const val PENDING = "PENDING"
        const val DONE = "DONE"
    }
}

internal fun createAgentOperations(db: SQLiteDatabase) {
    // IF NOT EXISTS keeps this idempotent for upgrades that add the table on an existing database.
    db.execSQL(
        """CREATE TABLE IF NOT EXISTS agent_operations (
            id TEXT PRIMARY KEY NOT NULL,
            tool TEXT NOT NULL,
            status TEXT NOT NULL,
            task_id TEXT NOT NULL DEFAULT '',
            expected_version INTEGER,
            intent_json TEXT NOT NULL DEFAULT '',
            result_json TEXT NOT NULL DEFAULT '',
            error TEXT NOT NULL DEFAULT '',
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL
        )""".trimIndent(),
    )
    db.execSQL("CREATE INDEX IF NOT EXISTS agent_operations_status_idx ON agent_operations(status, updated_at)")
}
