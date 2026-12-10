// Versioned local store for organizer entities: project and tag edits, day plans, list templates
// and board columns. Each row is a JSON snapshot plus sync bookkeeping (version, dirty, request,
// conflict, failure), and one pull cursor lives in organizer_checkpoint.
// A prepared request is persisted so retries reuse its mutationId, and remote changes to dirty
// rows are staged as conflicts instead of overwriting unuploaded edits. Mirrored by
// harmony/entry/src/main/ets/data/OrganizerStore.ets (same entity kinds and versioned snapshots).
package com.qinghui.tasks.data

import android.content.ContentValues
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import org.json.JSONObject
import java.util.UUID

internal enum class OrganizerKind(val wire: String) {
    Project("project"), Tag("tag"), DayPlan("dayPlan"), ListTemplate("listTemplate"), BoardColumns("boardColumns");

    companion object {
        fun fromWire(value: String): OrganizerKind? = entries.firstOrNull { it.wire == value }
    }
}

internal data class OrganizerKey(val kind: OrganizerKind, val id: String)

internal data class OrganizerSnapshot(
    val key: OrganizerKey,
    val version: Long,
    val modifiedAt: Long,
    val data: String,
) {
    fun toJson(): JSONObject = JSONObject()
        .put("kind", key.kind.wire).put("id", key.id).put("version", version)
        .put("modifiedAt", modifiedAt).put("data", JSONObject(data))

    companion object {
        fun fromJson(json: JSONObject): OrganizerSnapshot {
            val kind = requireNotNull(OrganizerKind.fromWire(json.getString("kind")))
            return OrganizerSnapshot(
                OrganizerKey(kind, json.getString("id")),
                json.getLong("version"), json.getLong("modifiedAt"), json.getJSONObject("data").toString(),
            )
        }
    }
}

internal data class OrganizerRow(
    val snapshot: OrganizerSnapshot,
    val editedAt: Long = 0,
    val dirty: Boolean = false,
    val hidden: Boolean = false,
    val request: String = "",
    val conflict: OrganizerSnapshot? = null,
    val failure: String = "",
) {
    val key get() = snapshot.key
    val data get() = JSONObject(snapshot.data)
    val label get() = data.optString("name", key.id)
}

internal class OrganizerStore(private val db: SQLiteDatabase) {
    fun rows(kind: OrganizerKind): List<OrganizerRow> = db.query(
        "organizer", null, "kind = ?", arrayOf(kind.wire), null, null, "edited_at, id",
    ).use { cursor -> buildList { while (cursor.moveToNext()) add(cursor.toOrganizerRow()) } }

    fun row(key: OrganizerKey): OrganizerRow? = db.query(
        "organizer", null, "kind = ? AND id = ?", key.args(), null, null, null,
    ).use { cursor -> if (cursor.moveToFirst()) cursor.toOrganizerRow() else null }

    fun cursor(): Long = db.rawQuery("SELECT cursor FROM organizer_checkpoint", null).use {
        if (it.moveToFirst()) it.getLong(0) else 0
    }

    fun edit(key: OrganizerKey, data: JSONObject) = transaction {
        val current = row(key)
        // Re-editing identical content must not dirty the row; hiding is presentation-only, so a
        // new edit also makes the row visible again.
        if (current != null && current.snapshot.data == data.toString() && !current.hidden) return@transaction
        val snapshot = current?.snapshot ?: OrganizerSnapshot(key, 0, 0, data.toString())
        put(
            (current ?: OrganizerRow(snapshot)).copy(
                snapshot = snapshot.copy(data = data.toString()),
                // Strictly monotonic so two edits in the same millisecond keep a stable order.
                editedAt = maxOf(System.currentTimeMillis(), (current?.editedAt ?: 0) + 1),
                dirty = true,
                hidden = false,
                failure = "",
            ),
        )
    }

    fun importOrEditTags(projectId: String, tags: List<ProjectTag>) = transaction {
        tags.forEach { tag ->
            val key = OrganizerKey(OrganizerKind.Tag, tag.id)
            val current = row(key)
            require(current == null || current.data.optString("projectId") == projectId) { "标签不能移到其他清单" }
            require(tag.name.isNotBlank() && tag.name.codePointCount(0, tag.name.length) <= 120) { "请输入 1 到 120 字的标签名称" }
            edit(key, tag.organizerData(projectId))
        }
    }

    fun hide(key: OrganizerKey, currentData: JSONObject) = transaction {
        // Hiding removes a tag/project from local navigation only; it is not a server tombstone,
        // so dirty is cleared and no mutation is queued.
        val current = row(key) ?: OrganizerRow(OrganizerSnapshot(key, 0, 0, currentData.toString()))
        put(current.copy(hidden = true, dirty = false, request = "", conflict = null, failure = ""))
    }

    fun seed(metadata: List<OrganizerSnapshot>, legacyOnly: Map<OrganizerKey, JSONObject>) = transaction {
        metadata.forEach(::integrate)
        legacyOnly.forEach { (key, data) ->
            if (row(key) == null) edit(key, data)
        }
    }

    fun applyPage(changes: List<OrganizerSnapshot>, nextCursor: Long) = transaction {
        // The cursor is a resumable watermark: reject a regression, and commit changes and cursor
        // together so a crash cannot skip a page.
        require(nextCursor >= cursor()) { "组织同步游标回退" }
        changes.forEach(::integrate)
        db.execSQL("UPDATE organizer_checkpoint SET cursor = ? WHERE id = 1", arrayOf(nextCursor))
    }

    fun importIfMissing(entities: Map<OrganizerKey, JSONObject>) = transaction {
        entities.forEach { (key, data) ->
            if (row(key) == null) edit(key, data)
        }
    }

    fun prepare(key: OrganizerKey, deviceId: String): JSONObject? = transaction {
        val current = row(key) ?: return@transaction null
        if (!current.dirty || current.hidden) return@transaction null
        // Return the persisted request unchanged so a retry after a crash resends the same
        // mutationId and the server can deduplicate it.
        if (current.request.isNotBlank()) return@transaction JSONObject(current.request)
        // A negative version marks a project/tag seeded from /v1/metadata without an organizer
        // version. Conflicts and failed pushes wait for the user instead of being retried blindly.
        if (current.snapshot.version < 0 || current.conflict != null || current.failure.isNotBlank()) {
            return@transaction null
        }
        val request = JSONObject()
            .put("mutationId", UUID.randomUUID().toString())
            .put("baseVersion", current.snapshot.version)
            .put("updatedAt", current.editedAt)
            .put("updatedBy", deviceId)
            .put("data", current.data)
        put(current.copy(request = request.toString()))
        request
    }

    fun acknowledge(key: OrganizerKey, request: JSONObject, remote: OrganizerSnapshot) = transaction {
        val current = currentRequest(key, request) ?: return@transaction
        require(key == remote.key && remote.version > 0) { "组织同步回执与编辑不匹配" }
        // A local edit that landed while the request was in flight survives the ack and stays
        // dirty; a newer remote snapshot stays staged as a conflict until the user resolves it.
        val laterEdit = current.editedAt != request.getLong("updatedAt")
        val laterRemote = current.conflict?.takeIf { it.version > remote.version }
        val snapshot = if (laterEdit) remote.copy(data = current.snapshot.data) else laterRemote ?: remote
        put(current.copy(
            snapshot = snapshot, dirty = laterEdit, request = "",
            conflict = laterRemote.takeIf { laterEdit }, failure = "",
        ))
    }

    fun reject(
        key: OrganizerKey,
        request: JSONObject,
        remote: OrganizerSnapshot? = null,
        failure: String = "",
    ) = transaction {
        val current = currentRequest(key, request) ?: return@transaction
        require(remote == null || remote.key == key)
        // Keep the newest remote snapshot seen so far; resolution later chooses server or local.
        val newest = listOfNotNull(remote, current.conflict).maxByOrNull { it.version }
        put(current.copy(request = "", conflict = newest, failure = failure))
    }

    fun resolve(key: OrganizerKey, useServer: Boolean) = transaction {
        val current = row(key) ?: return@transaction
        val remote = current.conflict
        if (useServer && remote == null) return@transaction
        put(current.copy(
            snapshot = when {
                remote == null -> current.snapshot
                useServer -> remote
                else -> remote.copy(data = current.snapshot.data)
            },
            editedAt = maxOf(System.currentTimeMillis(), current.editedAt + 1),
            dirty = !useServer, request = "", conflict = null, failure = "",
        ))
    }

    private fun integrate(remote: OrganizerSnapshot) {
        val current = row(remote.key)
        if (current == null) {
            put(OrganizerRow(remote))
        } else if (remote.version > current.snapshot.version && remote.version > (current.conflict?.version ?: -2)) {
            when {
                !current.dirty -> put(current.copy(snapshot = remote))
                // -1 is a seed placeholder for entities the server has not assigned a version to;
                // keep the local payload and wait for a real server version.
                current.snapshot.version < 0 -> put(current.copy(snapshot = remote.copy(data = current.snapshot.data)))
                else -> put(current.copy(conflict = remote))
            }
        }
    }

    private fun currentRequest(key: OrganizerKey, request: JSONObject): OrganizerRow? =
        // Only the row that still owns this mutationId may apply its acknowledgement.
        row(key)?.takeIf { it.request.isNotBlank() &&
            JSONObject(it.request).getString("mutationId") == request.getString("mutationId") }

    private fun put(row: OrganizerRow) {
        db.insertWithOnConflict("organizer", null, ContentValues().apply {
            put("kind", row.key.kind.wire)
            put("id", row.key.id)
            put("version", row.snapshot.version)
            put("modified_at", row.snapshot.modifiedAt)
            put("edited_at", row.editedAt)
            put("data", row.snapshot.data)
            put("dirty", row.dirty)
            put("hidden", row.hidden)
            put("request", row.request)
            put("conflict", row.conflict?.toJson()?.toString().orEmpty())
            put("failure", row.failure)
        }, SQLiteDatabase.CONFLICT_REPLACE).also { check(it != -1L) { "组织数据保存失败" } }
    }

    private fun Cursor.toOrganizerRow() = OrganizerRow(
        OrganizerSnapshot(
            OrganizerKey(requireNotNull(OrganizerKind.fromWire(getString(0))), getString(1)),
            getLong(2), getLong(3), getString(5),
        ),
        editedAt = getLong(4),
        dirty = getInt(6) != 0,
        hidden = getInt(7) != 0,
        request = getString(8),
        conflict = getString(9).takeIf(String::isNotBlank)?.let { OrganizerSnapshot.fromJson(JSONObject(it)) },
        failure = getString(10),
    )

    private fun OrganizerKey.args() = arrayOf(kind.wire, id)

    private inline fun <T> transaction(block: () -> T): T {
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
                """CREATE TABLE organizer (
                    kind TEXT NOT NULL,
                    id TEXT NOT NULL,
                    version INTEGER NOT NULL,
                    modified_at INTEGER NOT NULL,
                    edited_at INTEGER NOT NULL,
                    data TEXT NOT NULL,
                    dirty INTEGER NOT NULL,
                    hidden INTEGER NOT NULL,
                    request TEXT NOT NULL,
                    conflict TEXT NOT NULL,
                    failure TEXT NOT NULL,
                    PRIMARY KEY(kind, id)
                )""".trimIndent(),
            )
            db.execSQL("CREATE TABLE organizer_checkpoint (id INTEGER PRIMARY KEY, cursor INTEGER NOT NULL)")
            db.execSQL("INSERT INTO organizer_checkpoint (id, cursor) VALUES (1, 0)")
        }
    }
}
