package com.qinghui.tasks.sync

import android.net.Uri
import com.qinghui.tasks.data.TaskCategory
import org.json.JSONObject
import java.io.IOException
import java.util.UUID

internal class HttpCategorySync(
    private val store: TaskCategoryStore,
    private val device: String,
    private val write: (String, JSONObject) -> JSONObject,
) {
    fun push(metadata: JSONObject): Int {
        val remote = metadataRows(metadata).associateBy { it.first.id }
        var pushed = 0
        val expected = store.all().associateByTo(linkedMapOf()) { it.id }
        for (local in expected.values) {
            val (server, version) = remote[local.id] ?: (null to 0L)
            // Skip rows that were never edited (updatedAt 0) or are already the same/newer remotely.
            if (local.updatedAt <= 0L || (server != null && (sameContent(local, server) || local.updatedAt <= server.updatedAt))) continue
            val data = JSONObject().put("name", local.name).put("color", local.color).put("icon", local.icon)
                .put("deleted", local.deletedAt != null)
            // Derive the mutation id from the edit intent so a retry of the same edit is
            // deduplicated by the server instead of creating a second write.
            val intent = listOf(device, local.id, version, local.updatedAt, data.toString()).joinToString("|")
            val response = write("/v1/organizer/category/${Uri.encode(local.id)}", JSONObject()
                .put("mutationId", UUID.nameUUIDFromBytes(intent.toByteArray(Charsets.UTF_8)).toString())
                .put("updatedBy", device).put("updatedAt", local.updatedAt).put("baseVersion", version).put("data", data))
            val entity = response.getJSONObject("entity")
            val modified = entity.getLong("modifiedAt")
            // A receipt must describe this exact category with a positive server version; otherwise
            // the local row would be marked synced against an unknown remote state.
            if (entity.getString("kind") != "category" || entity.getString("id") != local.id || modified <= 0 || entity.getLong("version") < 1) {
                throw IOException("分类写入回执不完整，请重新同步")
            }
            val receipt = local.copy(updatedAt = modified, deletedAt = local.deletedAt?.let { modified })
            store.mergeRemote(receipt, local)
            expected[local.id] = receipt
            pushed++
        }
        store.acknowledge(expected.values.toList())
        return pushed
    }

    companion object {
        private fun sameContent(a: TaskCategory, b: TaskCategory) = a.name == b.name && a.icon == b.icon &&
            a.color.equals(b.color, ignoreCase = true) && (a.deletedAt != null) == (b.deletedAt != null)

        fun metadataRows(root: JSONObject): List<Pair<TaskCategory, Long>> = buildList {
            for (key in listOf("categories", "categoryTombstones")) {
                val rows = root.optJSONArray(key) ?: continue
                for (index in 0 until rows.length()) {
                    val row = rows.optJSONObject(index) ?: continue
                    val id = row.optString("id").takeIf { it.isNotBlank() } ?: continue
                    add(TaskCategory(id, row.optString("name", id), row.optString("color", "#27AE60"),
                        row.optString("icon", ""), row.optLong("updatedAt"), row.optLong("deletedAt").takeIf { it > 0L }) to row.optLong("version"))
                }
            }
        }
    }
}
