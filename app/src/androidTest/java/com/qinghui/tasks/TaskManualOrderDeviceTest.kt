package com.qinghui.tasks

import android.database.sqlite.SQLiteDatabase
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performTouchInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.qinghui.tasks.commands.TaskCommandCoordinator
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskDatabase
import com.qinghui.tasks.data.TaskEditBatch
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.TaskRepository
import com.qinghui.tasks.data.TaskReorder
import com.qinghui.tasks.data.TaskRowEdit
import com.qinghui.tasks.data.TaskWorkspace
import com.qinghui.tasks.data.tasksInManualOrder
import kotlinx.coroutines.runBlocking
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.util.UUID

@RunWith(AndroidJUnit4::class)
class TaskManualOrderDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    @Test
    fun dragsAHandleAndPersistsOnlyAfterReleaseWithinItsGroup() {
        val pinned = Task(id = "p", title = "排列置顶", pinned = true)
        val a = Task(id = "a", title = "排列甲", sortOrder = 1024, dirty = false)
        val b = Task(id = "b", title = "排列乙", sortOrder = 2048, dirty = false)
        val c = Task(id = "c", title = "排列丙", sortOrder = 3072, dirty = false, serverVersion = 3)
        val original = listOf(pinned, a, b, c)
        val name = "manual-order-${UUID.randomUUID()}.db"
        val context = compose.activity.applicationContext
        val repository = TaskRepository(context, name)
        val database = TaskDatabase(context, name)
        try {
            database.upsertAll(original)
            var tasks by mutableStateOf(original)
            var request by mutableStateOf<TaskReorder?>(null)
            compose.setContent {
                TestTheme {
                    TaskPageContent(
                        currentTab = TaskTab.Inbox, currentTasks = tasks,
                        overdueTasks = emptyList(), selectedDate = Task.today(),
                        categories = emptyList(), projects = TaskProject.defaultProjects, kanbanStatuses = emptyList(),
                        query = "", completedMode = CompletedTasksMode.Show,
                        onTaskToggle = { error("拖动不应完成任务") },
                        onTaskEdit = { error("拖动不应打开任务") },
                        onTaskQuickActions = { error("手柄不应打开快捷操作") },
                        onSkipOccurrence = {}, onMoveOverdue = { _, _ -> },
                        modifier = Modifier.fillMaxSize(),
                        onManualReorder = { request = it },
                    )
                }
            }
            val handle = compose.onNodeWithContentDescription("拖动排序：${c.title}")
            val sourceTop = handle.fetchSemanticsNode().boundsInRoot.top
            val destination = compose.onNodeWithContentDescription("拖动排序：${b.title}")
                .fetchSemanticsNode().boundsInRoot
            handle.performTouchInput {
                down(center)
                moveTo(Offset(center.x, destination.top + destination.height / 4 - sourceTop))
            }
            compose.runOnIdle { assertEquals(null, request) }
            assertEquals(3072L, database.byId(c.id)?.sortOrder)
            handle.performTouchInput { up() }
            compose.waitUntil(8_000) { request != null }
            val reorder = compose.runOnIdle { checkNotNull(request) }
            val commands = TaskCommandCoordinator(context, repository)
            val outcome = runBlocking {
                commands.reorderTasks(TaskWorkspace.generation.value, reorder)
            }
            assertEquals(listOf(c.id), outcome.batch.edits.map { it.after.id })
            val saved = database.byId(c.id)!!
            assertEquals(1536L, saved.sortOrder)
            assertEquals(3L, saved.serverVersion)
            assertTrue(saved.dirty)
            compose.runOnIdle {
                tasks = tasksInManualOrder(database.all())
                request = null
            }

            val newTop = handle.fetchSemanticsNode().boundsInRoot.top
            val pinnedBounds = compose.onNodeWithText(pinned.title).fetchSemanticsNode().boundsInRoot
            handle.performTouchInput {
                down(center)
                moveTo(Offset(center.x, pinnedBounds.center.y - newTop))
                up()
            }
            compose.runOnIdle { assertEquals(null, request) }
            TaskDatabase(context, name).use { reopened ->
                assertEquals(listOf("p", "a", "c", "b"), tasksInManualOrder(reopened.all()).map { it.id })
                assertEquals(a, reopened.byId(a.id))
                assertEquals(b, reopened.byId(b.id))
            }
        } finally {
            database.close()
            runBlocking { repository.close() }
            context.deleteDatabase(name)
        }
    }

    @Test
    fun migratesOldRowsAndKeepsAnAcknowledgedSortEditWithANewerLocalEdit() {
        val context = compose.activity.applicationContext
        val name = "manual-migration-${UUID.randomUUID()}.db"
        try {
            val old = Task(id = "old", title = "旧记录", dirty = false)
            val oldSynced = Task(
                id = "synced", title = "尚未推送的标题", dirty = true, serverVersion = 8,
                httpRemoteJson = """{"sortOrder":2048}""",
            )
            TaskDatabase(context, name).use { it.upsertAll(listOf(old, oldSynced)) }
            SQLiteDatabase.openDatabase(context.getDatabasePath(name).path, null, SQLiteDatabase.OPEN_READWRITE).use {
                for (column in listOf(
                    "sort_order",
                    "deadline_date",
                    "completed_at",
                    "deleted_at",
                    "purged_at",
                    "restore_pending",
                    "updated_by",
                    "local_version",
                    "timezone",
                    "all_day",
                )) {
                    it.execSQL("ALTER TABLE tasks DROP COLUMN $column")
                }
                for (table in listOf("organizer", "organizer_checkpoint", "task_http_outbox")) {
                    it.execSQL("DROP TABLE $table")
                }
                it.version = 12
            }
            TaskDatabase(context, name).use { migrated ->
                assertEquals(old.copy(timezone = ""), migrated.byId(old.id))
                val sending = migrated.byId(oldSynced.id)!!
                assertEquals(2048L, sending.sortOrder)
                val entry = requireNotNull(migrated.stageHttpMutation(sending, JSONObject()
                    .put("mutationId", "manual-order-update").put("op", "upsert").put("baseVersion", 8)))
                migrated.save(sending.copy(sortOrder = 4096L, title = "后续编辑"))
                val local = requireNotNull(migrated.byId(sending.id))
                val remote = sending.copy(dirty = false, serverVersion = 9, serverRevision = 33)
                migrated.acknowledgeHttpMutation(entry, remote)
                assertEquals(local.copy(serverVersion = 9, serverRevision = 33), migrated.byId(sending.id))

                // If a later write in the transaction fails, the preceding sort update rolls back.
                val current = migrated.byId(sending.id)!!
                val missing = Task(id = "missing", title = "无记录")
                assertThrows(IllegalStateException::class.java) {
                    migrated.editTaskRows(setOf(current.id, missing.id)) {
                        TaskEditBatch(
                            2,
                            listOf(TaskRowEdit(current, current.copy(sortOrder = 512)), TaskRowEdit(missing, missing)),
                        )
                    }
                }
                assertEquals(current, migrated.byId(sending.id))
            }
        } finally {
            context.deleteDatabase(name)
        }
    }
}
