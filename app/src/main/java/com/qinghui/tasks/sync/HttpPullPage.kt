// Validate the default task-only stream before committing a cursor. See docs/API.md
// and HarmonyOS SyncCursorLogic.ets. Legacy tombstones may omit task content,
// but an incomplete active row must never replace an existing task.
package com.qinghui.tasks.sync

import com.qinghui.tasks.interaction.QhControlPolicy
import org.json.JSONObject

private fun Any?.wireInteger(): Long? = when (this) {
    is Int -> toLong()
    is Long -> this
    else -> null
}

internal fun validTaskPullPage(page: JSONObject, since: Long): Boolean {
    val end = page.opt("revision").wireInteger() ?: return false
    val more = page.opt("hasMore") as? Boolean ?: return false
    val changes = page.optJSONArray("changes") ?: return false
    val revisions = (0 until changes.length()).map { i ->
        val change = changes.optJSONObject(i) ?: return false
        val entity = change.optJSONObject("entity") ?: return false
        val id = change.opt("entityId") as? String ?: return false
        val deleted = change.opt("operation") == "delete"
        if (change.opt("entityType") != "task" || id.isBlank() ||
            (!deleted && change.opt("operation") != "upsert") ||
            ((!deleted || entity.has("id")) && entity.opt("id") != id) ||
            (!deleted && (entity.opt("title") as? String).isNullOrBlank()) ||
            (entity.opt("version").wireInteger() ?: 0) <= 0
        ) return false
        change.opt("revision").wireInteger() ?: return false
    }
    return QhControlPolicy.validPullPage(since, end, more, revisions)
}
