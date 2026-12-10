// Stage-and-send of local task mutations. Candidates are dirty, conflict-free rows; new children
// wait for an accepted parent, and tasks in projects the server does not know are skipped.
// A conflict response drops the rejected mutation ids and their dependent children, then resends
// the rest; batch-level 4xx/purged errors are split so one bad mutation cannot block the queue.
// Harmony counterpart: harmony/entry/src/main/ets/data/SyncEngine.ets (push section).
package com.qinghui.tasks.sync

import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskDatabase
import com.qinghui.tasks.data.TaskOutboxEntry
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.remoteIsDeleted
import com.qinghui.tasks.data.remoteIsPurged
import com.qinghui.tasks.data.taskTimestamp
import com.qinghui.tasks.data.tasksInParentOrder
import com.qinghui.tasks.interaction.QhControlPolicy
import com.qinghui.tasks.data.toTaskInstant
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

internal class HttpTaskPush(
    private val database: TaskDatabase,
    private val deviceId: String,
    private val request: (JSONObject) -> JSONObject,
) {
    var pushed = 0
        private set
    var duplicates = 0
        private set
    var conflicts = 0
        private set
    val rejections = linkedMapOf<String, String>()

    fun resume() {
        // Replay only queue entries whose task is still conflict-free; a task with a stored
        // conflict must wait for the user's resolution.
        send(database.pendingHttpMutations().filter { entry ->
            database.byId(entry.taskId)?.hasHttpSyncConflict != true
        })
    }

    fun stageAndSend(tasks: List<Task>, projects: Map<String, TaskProject>, missingProjects: Set<String>) {
        // A tombstone is only worth uploading when the server knew the task (or its purge state);
        // a purely local delete is never sent because the server has nothing to delete.
        val candidates = tasks.filter {
            it.dirty && !it.hasHttpSyncConflict && it.id !in rejections && it.projectId !in missingProjects &&
                (!it.deleted || (it.serverVersion > 0 && (!it.remoteIsDeleted() || it.purgedAt != null || it.remoteIsPurged())))
        }
        val ordered = tasksInParentOrder(candidates)
        // Parents accepted earlier in this run (or already on the server) are valid parent targets;
        // otherwise a new child would reference an id the server has never seen.
        val acceptedParents = tasks.asSequence().filter { it.serverVersion > 0 && !it.remoteIsDeleted() }
            .mapTo(hashSetOf()) { it.id }
        val entries = ordered.mapNotNull { task ->
            if (!task.deleted && !task.restorePending && task.parentId != null &&
                task.parentId !in acceptedParents && task.serverVersion <= 0
            ) return@mapNotNull null
            val entry = database.stageHttpMutation(task, task.httpMutation(projects[task.projectId]))
            if (entry != null && !task.deleted) acceptedParents += task.id
            entry
        }
        send(entries)
    }

    private fun send(entries: List<TaskOutboxEntry>) {
        entries.chunked(QhControlPolicy.syncPushBatch).forEach(::sendBatch)
    }

    private fun sendBatch(entries: List<TaskOutboxEntry>) {
        if (entries.isEmpty()) return
        val body = JSONObject().put("deviceId", deviceId)
            .put("mutations", JSONArray().apply { entries.forEach { put(it.command) } })
        val response = try {
            request(body)
        } catch (failure: HttpSyncFailure) {
            if (failure.status == 409 && failure.code == "CONFLICT") {
                val conflicts = failure.body.optJSONArray("conflicts") ?: throw failure
                // Store each server entity as the local conflict and resend the mutations that were
                // not rejected. Children of a rejected parent are skipped because their parent
                // will not exist.
                val rejected = buildSet {
                    for (index in 0 until conflicts.length()) {
                        val conflict = conflicts.getJSONObject(index)
                        val id = conflict.getString("mutationId")
                        val entry = entries.firstOrNull { it.mutationId == id } ?: continue
                        val remote = conflict.getJSONObject("serverEntity")
                        require(remote.optString("id") == entry.taskId) { "任务冲突回执不匹配" }
                        database.rejectHttpMutation(entry, remote.toString(), remote.httpDeleted())
                        add(id)
                    }
                }
                if (rejected.isEmpty()) throw failure
                this.conflicts += rejected.size
                val rejectedTasks = entries.filter { it.mutationId in rejected }.mapTo(hashSetOf()) { it.taskId }
                sendBatch(entries.filterNot { it.mutationId in rejected || it.createsChildOf(rejectedTasks) })
                return
            }
            if (failure.status == 409 && failure.code == "TASK_PURGED") {
                // The task no longer exists on the server. A single-mutation batch can be closed
                // immediately; a larger batch is split to isolate the purged task.
                if (entries.size == 1) {
                    val entry = entries.single()
                    database.purgeAfterServerRejection(entry, System.currentTimeMillis())
                    rejections[entry.taskId] = "任务已被彻底删除，无法恢复"
                } else {
                    val middle = entries.size / 2
                    sendBatch(entries.subList(0, middle))
                    sendBatch(entries.subList(middle, entries.size))
                }
                return
            }
            if (failure.status in setOf(400, 404, 422)) {
                // A validation/not-found rejection is permanent for this mutation: drop it, report
                // the reason, and bisect the batch so one bad row does not fail its siblings.
                if (entries.size == 1) {
                    val entry = entries.single()
                    database.discardHttpMutation(entry)
                    rejections[entry.taskId] = when (entry.operation) {
                        "restore" -> "服务器未接受恢复，请检查目标清单和服务器版本"
                        else -> "服务器未接受任务编辑（${failure.code.ifBlank { failure.status.toString() }}）"
                    }
                } else {
                    val middle = entries.size / 2
                    sendBatch(entries.subList(0, middle))
                    sendBatch(entries.subList(middle, entries.size))
                }
                return
            }
            throw failure
        }

        val accepted = response.getJSONArray("accepted").stringSet()
        val repeated = response.getJSONArray("duplicates").stringSet()
        val entities = response.getJSONArray("entities")
        // The response contract is positional: one entity per sent mutation, in order. A partial
        // response keeps the outbox intact for a retry.
        check(entities.length() == entries.size && entries.all { it.mutationId in accepted || it.mutationId in repeated }) {
            "任务同步回执不完整，将保留队列重试"
        }
        val revision = response.getLong("revision")
        val rows = entries.mapIndexed { index, entry ->
            val entity = entities.getJSONObject(index)
            check(entity.optString("id") == entry.taskId) { "任务同步回执顺序不匹配" }
            taskFromHttp(entity, revision, database.byId(entry.taskId))
        }
        entries.zip(rows).forEach { (entry, row) -> database.acknowledgeHttpMutation(entry, row) }
        pushed += accepted.size
        duplicates += repeated.size
    }
}

private fun TaskOutboxEntry.createsChildOf(ids: Set<String>): Boolean =
    baseVersion == 0L && command.optJSONObject("entity")?.optString("parentId") in ids

private fun JSONArray.stringSet(): Set<String> = (0 until length()).mapTo(hashSetOf(), ::getString)

internal fun JSONObject.httpDeleted(): Boolean = taskTimestamp(opt("deletedAt")) != null

private fun Task.httpMutation(project: TaskProject?): JSONObject {
    val operation = when {
        deleted -> "delete"
        restorePending -> "restore"
        else -> "upsert"
    }
    return JSONObject().put("mutationId", "and:${UUID.randomUUID()}")
        .put("entityType", "task").put("entityId", id).put("op", operation).put("baseVersion", serverVersion)
        .apply {
            when (operation) {
                "restore" -> put("entity", JSONObject().put("projectId", projectId))
                "upsert" -> put("entity", toHttpJson(project))
                "delete" -> if (purgedAt != null || remoteIsPurged()) {
                    put(
                        "entity",
                        JSONObject().put("purgedAt", purgedAt?.toTaskInstant() ?: JSONObject.NULL),
                    )
                }
            }
        }
}
