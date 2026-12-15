package com.qinghui.tasks

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.qinghui.tasks.data.DayPlanItem
import com.qinghui.tasks.data.ManagedTagSave
import com.qinghui.tasks.data.OrganizerKey
import com.qinghui.tasks.data.OrganizerKind
import com.qinghui.tasks.data.OrganizerSnapshot
import com.qinghui.tasks.data.ProjectTag
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskDatabase
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.dayPlanItems
import com.qinghui.tasks.data.dayPlanJson
import com.qinghui.tasks.data.toTaskInstant
import com.qinghui.tasks.sync.HttpTaskPush
import com.qinghui.tasks.sync.taskFromHttp
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.util.UUID

@RunWith(AndroidJUnit4::class)
class PlanningPersistenceTest {
    private val context get() = InstrumentationRegistry.getInstrumentation().targetContext

    @Test
    fun managementRejectsDuplicateTagNamesAndKeepsAnEditedTagInItsProject() {
        val name = "managed-tag-${UUID.randomUUID()}.db"
        try {
            TaskDatabase(context, name).use { db ->
                val first = ProjectTag(id = "first", name = "Work")
                val second = ProjectTag(id = "second", name = "Home", color = "#0099AA")
                db.organizer().importOrEditTags("inbox", listOf(first, second))
                assertEquals(ManagedTagSave.Duplicate, db.saveManagedTag("inbox", null, " work "))
                assertEquals(ManagedTagSave.Duplicate, db.saveManagedTag("inbox", second.id, "WORK"))
                val key = OrganizerKey(OrganizerKind.Tag, second.id)
                assertEquals("Home", db.organizer().row(key)?.label)
                assertEquals(ManagedTagSave.Unavailable, db.saveManagedTag("unavailable", second.id, "Personal"))
                assertEquals(ManagedTagSave.Saved, db.saveManagedTag("inbox", second.id, "Personal"))
                val updated = requireNotNull(db.organizer().row(key))
                assertEquals("Personal", updated.label)
                assertEquals("inbox", updated.data.optString("projectId"))
                assertEquals(second.color, updated.data.optString("color"))
            }
        } finally {
            context.deleteDatabase(name)
        }
    }

    @Test
    fun trashUndoOnlyClearsTheExactRowsPurgedByThatOperation() {
        val name = "trash-receipt-${UUID.randomUUID()}.db"
        try {
            TaskDatabase(context, name).use { db ->
                val a = Task(id = "a", title = "另一设备先清理")
                val b = Task(id = "b", title = "本次清理")
                val c = Task(id = "c", title = "本次清理后又被清理")
                listOf(a, b, c).forEach { db.save(it); db.softDelete(it.id, preserveForBackup = false) }
                val now = System.currentTimeMillis()
                db.purgeFromTrash(listOf(a.id), now)
                val receipt = db.purgeFromTrash(listOf(a.id, b.id, c.id), now + 1)
                assertEquals(listOf(b.id, c.id), receipt.map { it.id })

                val oldC = receipt.single { it.id == c.id }
                db.clearTrashPurge(listOf(oldC), now + 2)
                db.purgeFromTrash(listOf(c.id), now + 3)

                assertEquals(listOf(b.id), db.clearTrashPurge(receipt, now + 4).map { it.id })
                assertEquals(listOf(b.id), db.recentlyDeleted().map { it.id })
                assertEquals(now, db.byId(a.id)?.purgedAt)
                assertEquals(now + 3, db.byId(c.id)?.purgedAt)
            }
        } finally {
            context.deleteDatabase(name)
        }
    }

    @Test
    fun upgradeFrom13KeepsTasksAndBackfillsActualKnownCompletion() {
        val name = "planning-migration-${UUID.randomUUID()}.db"
        val completedAt = 1_790_000_000_000L
        try {
            TaskDatabase(context, name).use { helper ->
                helper.save(Task(id = "old", title = "旧版任务", completed = true,
                    httpRemoteJson = JSONObject().put("completedAt", completedAt.toTaskInstant()).toString()))
                val db = helper.writableDatabase
                listOf("deadline_date", "completed_at", "deleted_at", "purged_at", "restore_pending",
                    "updated_by", "local_version", "timezone", "all_day").forEach {
                    db.execSQL("ALTER TABLE tasks DROP COLUMN $it")
                }
                listOf("organizer", "organizer_checkpoint", "task_http_outbox").forEach { db.execSQL("DROP TABLE $it") }
                db.version = 13
            }
            TaskDatabase(context, name).use { helper ->
                val upgraded = requireNotNull(helper.byId("old"))
                assertEquals("旧版任务", upgraded.title)
                assertEquals("", upgraded.deadlineDate)
                assertEquals(completedAt, upgraded.completedAt)
                assertEquals(0L, helper.organizer().cursor())
            }
        } finally {
            context.deleteDatabase(name)
        }
    }

    @Test
    fun upgradeFrom17AddsPurgeMarkerWithoutHidingTombstones() {
        val name = "planning-purge-migration-${UUID.randomUUID()}.db"
        try {
            TaskDatabase(context, name).use { helper ->
                val task = Task(id = "deleted", title = "回收站旧任务")
                helper.save(task)
                helper.softDelete(task.id, preserveForBackup = false)
                val db = helper.writableDatabase
                db.execSQL("ALTER TABLE tasks DROP COLUMN purged_at")
                db.execSQL("ALTER TABLE tasks DROP COLUMN updated_by")
                db.execSQL("ALTER TABLE tasks DROP COLUMN local_version")
                db.execSQL("ALTER TABLE tasks DROP COLUMN timezone")
                db.execSQL("ALTER TABLE tasks DROP COLUMN all_day")
                db.version = 17
            }
            TaskDatabase(context, name).use { helper ->
                val upgraded = requireNotNull(helper.byId("deleted"))
                assertTrue(upgraded.deleted)
                assertEquals(null, upgraded.purgedAt)
                assertEquals(listOf("deleted"), helper.recentlyDeleted().map { it.id })
            }
        } finally {
            context.deleteDatabase(name)
        }
    }

    @Test
    fun upgradeFrom21BackfillsSyncEchoMetadata() {
        val name = "planning-echo-migration-${UUID.randomUUID()}.db"
        try {
            TaskDatabase(context, name).use { helper ->
                helper.save(
                    Task(
                        id = "synced",
                        title = "已同步任务",
                        dirty = false,
                        serverVersion = 5,
                        serverRevision = 9,
                    ),
                )
                val db = helper.writableDatabase
                db.execSQL("ALTER TABLE tasks DROP COLUMN updated_by")
                db.execSQL("ALTER TABLE tasks DROP COLUMN local_version")
                db.version = 21
            }
            TaskDatabase(context, name).use { helper ->
                val migrated = requireNotNull(helper.byId("synced"))
                assertEquals(5L, migrated.serverVersion)
                assertEquals(5L, migrated.localVersion)
                assertEquals("", migrated.updatedBy)
            }
        } finally {
            context.deleteDatabase(name)
        }
    }

    @Test
    fun purgeExpiredTrashUsesDeletionCutoffAndKeepsForeverRows() {
        val name = "planning-trash-retention-${UUID.randomUUID()}.db"
        val now = 1_800_000_000_000L
        val day = 24L * 60L * 60L * 1000L
        try {
            TaskDatabase(context, name).use { helper ->
                helper.upsertAll(
                    listOf(
                        Task(id = "old", title = "超过 30 天", deleted = true, deletedAt = now - 31 * day, dirty = false),
                        Task(id = "edge", title = "恰好 30 天", deleted = true, deletedAt = now - 30 * day, dirty = false),
                        Task(id = "recent", title = "仍在保留期", deleted = true, deletedAt = now - 1 * day, dirty = false),
                    ),
                )
                assertEquals(2, helper.purgeExpiredTrash(30, now))
                assertTrue(requireNotNull(helper.byId("old")).purgedAt != null)
                assertTrue(requireNotNull(helper.byId("edge")).purgedAt != null)
                assertEquals(null, requireNotNull(helper.byId("recent")).purgedAt)
                assertEquals(listOf("recent"), helper.recentlyDeleted().map { it.id })
                assertEquals(0, helper.purgeExpiredTrash(0, now))
            }
        } finally {
            context.deleteDatabase(name)
        }
    }

    @Test
    fun organizerRetryKeepsTheSameIntentAcrossRestartAndRebasesLaterLocalEdit() {
        val name = "planning-queue-${UUID.randomUUID()}.db"
        val key = OrganizerKey(OrganizerKind.DayPlan, "2026-11-26")
        val submitted = dayPlanJson(listOf(DayPlanItem("one"), DayPlanItem("two"))).toString()
        val later = dayPlanJson(listOf(DayPlanItem("two"), DayPlanItem("one"))).toString()
        try {
            val original = TaskDatabase(context, name).use { helper ->
                helper.organizer().apply {
                    edit(key, JSONObject(submitted))
                }.prepare(key, "device")!!.toString()
            }
            TaskDatabase(context, name).use { helper ->
                val store = helper.organizer()
                store.edit(key, JSONObject(later))
                assertEquals(original, store.prepare(key, "device")?.toString())
                store.applyPage(listOf(OrganizerSnapshot(key, 1, 25, submitted)), 35)
                store.acknowledge(key, JSONObject(original), OrganizerSnapshot(key, 1, 25, submitted))
                assertEquals(35L, store.cursor())
                assertTrue(store.row(key)?.dirty == true)
                val request = requireNotNull(store.prepare(key, "device"))
                assertEquals(1L, request.getLong("baseVersion"))
                assertEquals(listOf(DayPlanItem("two"), DayPlanItem("one")), request.getJSONObject("data").dayPlanItems())
                store.reject(key, request, OrganizerSnapshot(key, 2, 42, submitted))
                assertEquals(2L, store.row(key)?.conflict?.version)
                store.resolve(key, useServer = false)
                assertEquals(2L, store.prepare(key, "device")?.getLong("baseVersion"))
            }
        } finally {
            context.deleteDatabase(name)
        }
    }

    @Test
    fun restoreAfterInFlightDeleteUsesConfirmedVersionAndKeepsOnlySelectedTask() {
        val name = "planning-trash-${UUID.randomUUID()}.db"
        try {
            TaskDatabase(context, name).use { helper ->
                val parent = Task(id = "parent", title = "父任务", serverVersion = 1, dirty = false)
                val child = Task(id = "child", title = "单独删除", parentId = parent.id)
                helper.upsertAll(listOf(parent, child))
                helper.softDelete(parent.id, false)
                helper.softDelete(child.id, false)
                val delete = requireNotNull(helper.stageHttpMutation(requireNotNull(helper.byId(parent.id)), JSONObject()
                    .put("mutationId", "synthetic-delete").put("op", "delete").put("baseVersion", 1)))
                val restored = helper.restore(parent.id, TaskProject.defaultProjects.single())
                assertFalse(restored.restorePending)
                val deletedResponse = JSONObject().put("id", parent.id).put("title", parent.title).put("version", 2)
                    .put("deletedAt", 1_790_000_000_000L)
                helper.acknowledgeHttpMutation(delete, taskFromHttp(deletedResponse, 42))
                val latest = requireNotNull(helper.byId(parent.id))
                assertTrue(latest.restorePending)
                assertFalse(latest.deleted)
                assertEquals(2L, latest.serverVersion)
                assertEquals(listOf(child.id), helper.recentlyDeleted().map { it.id })
                assertEquals(parent.id, helper.byId(child.id)?.parentId)
            }
        } finally {
            context.deleteDatabase(name)
        }
    }
    @Test
    fun interruptedTaskPushReplaysTheSameMutationAndCompletionTime() {
        val name = "planning-network-${UUID.randomUUID()}.db"
        val completedAt = 1_790_000_000_000L
        val task = Task(id = "offline", title = "离线完成").withCompletion(true, completedAt)
        var original = ""
        try {
            TaskDatabase(context, name).use { db ->
                db.save(task)
                val client = HttpTaskPush(db, "fixture-device") { body ->
                    original = body.getJSONArray("mutations").getJSONObject(0).toString()
                    throw IOException("模拟已发送后断开")
                }
                val result = runCatching { client.stageAndSend(db.all(), emptyMap(), emptySet()) }
                assertTrue(result.exceptionOrNull() is IOException)
                assertEquals(1, db.pendingHttpMutations().size)
            }
            TaskDatabase(context, name).use { db ->
                val client = HttpTaskPush(db, "fixture-device") { body ->
                    val retried = body.getJSONArray("mutations").getJSONObject(0)
                    assertEquals(original, retried.toString())
                    val entity = retried.getJSONObject("entity").put("version", 1)
                    JSONObject().put("accepted", JSONArray())
                        .put("duplicates", JSONArray().put(retried.getString("mutationId")))
                        .put("entities", JSONArray().put(entity)).put("revision", 2)
                }
                client.resume()
                assertEquals(1, client.duplicates)
                assertEquals(0, db.pendingHttpMutations().size)
                assertEquals(completedAt, db.byId(task.id)?.completedAt)
                assertFalse(requireNotNull(db.byId(task.id)).dirty)
            }
        } finally {
            context.deleteDatabase(name)
        }
    }
    @Test
    fun newerRemoteEditAfterLostRestoreResponseBecomesAConflict() {
        val name = "planning-restore-conflict-${UUID.randomUUID()}.db"
        try {
            TaskDatabase(context, name).use { db ->
                val deletedAt = 1_790_000_000_000L
                db.save(Task(id = "restore", title = "本机快照", deleted = true, deletedAt = deletedAt,
                    serverVersion = 2, dirty = false, httpRemoteJson = JSONObject().put("deletedAt", deletedAt).toString()))
                val restored = db.restore("restore", TaskProject.defaultProjects.single())
                val command = db.stageHttpMutation(restored, JSONObject()
                    .put("mutationId", "synthetic-restore").put("op", "restore").put("baseVersion", 2))!!
                val remote = JSONObject().put("id", "restore").put("title", "对端更新").put("version", 4)
                db.acknowledgeHttpMutation(command, taskFromHttp(remote, 55))
                val row = requireNotNull(db.byId("restore"))
                assertEquals("本机快照", row.title)
                assertTrue(row.hasHttpSyncConflict)
                assertEquals(4L, JSONObject(row.httpConflictRemoteJson).getLong("version"))
            }
        } finally {
            context.deleteDatabase(name)
        }
    }

    @Test
    fun olderServerDeleteAcknowledgementDoesNotKeepPurgeDirty() {
        val name = "planning-old-server-purge-${UUID.randomUUID()}.db"
        try {
            TaskDatabase(context, name).use { db ->
                val deletedAt = 1_790_000_000_000L
                val task = Task(
                    id = "purged",
                    title = "兼容旧服务端",
                    deleted = true,
                    deletedAt = deletedAt,
                    purgedAt = deletedAt + 1_000,
                    serverVersion = 2,
                    dirty = true,
                    httpRemoteJson = JSONObject().put("deletedAt", deletedAt).toString(),
                )
                db.save(task)
                val command = requireNotNull(db.stageHttpMutation(task, JSONObject()
                    .put("mutationId", "synthetic-old-server-purge")
                    .put("op", "delete")
                    .put("baseVersion", 2)))
                val remote = JSONObject()
                    .put("id", task.id)
                    .put("title", task.title)
                    .put("version", 3)
                    .put("deletedAt", 1_790_000_001_000L)
                db.acknowledgeHttpMutation(command, taskFromHttp(remote, 43))
                val acknowledged = requireNotNull(db.byId(task.id))
                assertEquals(task.purgedAt, acknowledged.purgedAt)
                assertFalse(acknowledged.dirty)
            }
        } finally {
            context.deleteDatabase(name)
        }
    }
}
