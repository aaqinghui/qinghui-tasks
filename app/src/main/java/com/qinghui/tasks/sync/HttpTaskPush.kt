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
        send(database.pendingHttpMutations().filter { entry ->
            database.byId(entry.taskId)?.hasHttpSyncConflict != true
        })
    }

    fun stageAndSend(tasks: List<Task>, projects: Map<String, TaskProject>, missingProjects: Set<String>) {
        val candidates = tasks.filter {
            it.dirty && !it.hasHttpSyncConflict && it.id !in rejections && it.projectId !in missingProjects &&
                (!it.deleted || (it.serverVersion > 0 && (!it.remoteIsDeleted() || it.purgedAt != null || it.remoteIsPurged())))
        }
        val ordered = tasksInParentOrder(candidates)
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
