package com.qinghui.tasks

import android.app.AlarmManager
import android.content.Context
import androidx.test.core.app.ApplicationProvider
import com.qinghui.tasks.commands.TaskCommandCoordinator
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskRepository
import com.qinghui.tasks.data.TaskScreenData
import com.qinghui.tasks.data.TaskWorkspace
import com.qinghui.tasks.sync.TaskKanbanStatusStore
import com.qinghui.tasks.sync.TaskProjectStore
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.time.LocalDate

/**
 * Runs the real page-state read gate against a pausable local store. The undo itself goes
 * through the production workspace-guarded transaction; every step is ordered by a gate and
 * no test adds a delay.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class TaskCompletionUndoFlowTest {
    private val context: Context = ApplicationProvider.getApplicationContext()

    @Test
    fun staleReadAndReplayedUndoDoNotOverwriteTheFinalRow() = runBlocking {
        val repository = TaskRepository(context, "completion-undo-${System.nanoTime()}.db")
        val commands = TaskCommandCoordinator(context, repository)
        val projects = TaskProjectStore(context)
        val statuses = TaskKanbanStatusStore(context)
        val generation = TaskWorkspace.generation.value
        val screen = TaskScreenState(generation)
        val task = Task(id = "a", title = "任务 A", projectId = "inbox")
        repository.save(task)
        assertTrue(screen.reload { repository.loadScreenData(projects, statuses) })
        assertEquals(listOf("a"), screen.tasks.map { it.id })

        val gate = CompletableDeferred<Unit>()
        val started = CompletableDeferred<Unit>()
        var paused = false
        suspend fun pausedRead(): TaskScreenData {
            val snapshot = repository.loadScreenData(projects, statuses)
            if (!paused) {
                paused = true
                started.complete(Unit)
                gate.await()
            }
            return snapshot
        }
        val staleRead = launch { screen.reload { pausedRead() } }
        started.await()

        val completed = commands.toggleCompletion(task, generation)
        val receipt = requireNotNull(completed.undoTask)
        val notifications = List(2) { launch { screen.reload { repository.loadScreenData(projects, statuses) } } }
        var rejected = 0
        val undo = undoCompletedTask(commands, receipt, generation) { rejected += 1 }
        assertNotNull(undo)
        assertEquals(0, rejected)
        val afterUndo = launch { screen.reload { repository.loadScreenData(projects, statuses) } }

        gate.complete(Unit)
        (listOf(staleRead) + notifications + afterUndo).forEach { it.join() }

        assertEquals(listOf("a"), screen.tasks.map { it.id })
        assertEquals(1, screen.tasks.size)
        assertEquals(1, screen.tasks.count { !it.completed })
        assertEquals(0, screen.tasks.count { it.completed })
        assertFalse(repository.byId("a")!!.completed)

        // Replaying the same snackbar after the undo write is rejected by the transaction.
        val versionAfterUndo = repository.byId("a")!!.localVersion
        assertNull(undoCompletedTask(commands, receipt, generation) { rejected += 1 })
        assertEquals(1, rejected)
        assertEquals(versionAfterUndo, repository.byId("a")!!.localVersion)
        assertFalse(repository.byId("a")!!.completed)
    }

    @Test
    fun completionUsesTheCurrentRowInsteadOfTheStalePageSnapshot() = runBlocking {
        val repository = TaskRepository(context, "completion-snapshot-${System.nanoTime()}.db")
        val commands = TaskCommandCoordinator(context, repository)
        val generation = TaskWorkspace.generation.value
        val pageSnapshot = Task(id = "a", title = "页面旧标题", note = "页面旧备注", projectId = "inbox")
        repository.save(pageSnapshot)

        // A sync or another edit lands after the page rendered its snapshot.
        repository.save(
            pageSnapshot.copy(
                title = "同步后的标题",
                note = "同步后的备注",
                updatedAt = pageSnapshot.updatedAt + 10,
            ),
        )

        val outcome = commands.toggleCompletion(pageSnapshot, generation)

        val current = repository.byId("a")!!
        assertEquals("同步后的标题", current.title)
        assertEquals("同步后的备注", current.note)
        assertTrue(current.completed)
        assertEquals("同步后的标题", outcome.undoTask?.title)
    }

    @Test
    fun completionDoesNotReverseAStateThatAlreadyMatchesTheTarget() = runBlocking {
        val repository = TaskRepository(context, "completion-target-${System.nanoTime()}.db")
        val commands = TaskCommandCoordinator(context, repository)
        val generation = TaskWorkspace.generation.value
        val pageSnapshot = Task(id = "a", title = "任务 A", projectId = "inbox")
        repository.save(pageSnapshot)
        repository.save(
            pageSnapshot.copy(
                completed = true,
                completedAt = System.currentTimeMillis(),
                updatedAt = pageSnapshot.updatedAt + 10,
            ),
        )

        val outcome = commands.toggleCompletion(pageSnapshot, generation)

        assertFalse(outcome.applied)
        assertTrue(repository.byId("a")!!.completed)
    }

    @Test
    fun localEditAfterTheReceiptBlocksTheUndoAndKeepsTheNewFields() = runBlocking {
        val repository = TaskRepository(context, "completion-race-${System.nanoTime()}.db")
        val commands = TaskCommandCoordinator(context, repository)
        val generation = TaskWorkspace.generation.value
        val task = Task(id = "a", title = "任务 A", projectId = "inbox")
        repository.save(task)
        val receipt = requireNotNull(commands.toggleCompletion(task, generation).undoTask)

        val edited = repository.byId("a")!!.copy(
            title = "并发编辑后的标题",
            note = "并发编辑后的备注",
            updatedAt = System.currentTimeMillis(),
        )
        repository.save(edited)
        val versionAfterEdit = repository.byId("a")!!.localVersion
        assertTrue(versionAfterEdit > receipt.localVersion)

        var rejected = 0
        assertNull(undoCompletedTask(commands, receipt, generation) { rejected += 1 })
        assertEquals(1, rejected)
        val current = repository.byId("a")!!
        assertEquals("并发编辑后的标题", current.title)
        assertEquals("并发编辑后的备注", current.note)
        assertTrue(current.completed)
        assertEquals(versionAfterEdit, current.localVersion)
    }

    @Test
    fun syncEchoAfterTheReceiptBlocksTheUndo() = runBlocking {
        val repository = TaskRepository(context, "completion-sync-${System.nanoTime()}.db")
        val commands = TaskCommandCoordinator(context, repository)
        val generation = TaskWorkspace.generation.value
        val task = Task(id = "a", title = "任务 A", projectId = "inbox")
        repository.save(task)
        val receipt = requireNotNull(commands.toggleCompletion(task, generation).undoTask)

        val observed = repository.byId("a")!!
        val echo = observed.copy(
            title = "同步回执标题",
            serverVersion = observed.serverVersion + 1,
            localVersion = observed.localVersion + 1,
        )
        repository.applySyncResult(listOf(echo), listOf(observed), emptySet())

        var rejected = 0
        assertNull(undoCompletedTask(commands, receipt, generation) { rejected += 1 })
        assertEquals(1, rejected)
        val current = repository.byId("a")!!
        assertEquals("同步回执标题", current.title)
        assertTrue(current.completed)
    }

    @Test
    fun undoRearmsTheReminderForTheRestoredTask() = runBlocking {
        val repository = TaskRepository(context, "completion-reminder-${System.nanoTime()}.db")
        val commands = TaskCommandCoordinator(context, repository)
        val generation = TaskWorkspace.generation.value
        val task = Task(
            id = "reminder",
            title = "提醒任务",
            dueDate = LocalDate.now().plusDays(1).toString(),
            dueTime = "09:00",
            reminderTimesJson = "[\"09:00\"]",
        )
        repository.save(task)
        val receipt = requireNotNull(commands.toggleCompletion(task, generation).undoTask)

        var rejected = 0
        val undo = undoCompletedTask(commands, receipt, generation) { rejected += 1 }
        assertEquals(0, rejected)
        assertEquals(listOf("reminder"), undo?.reminderAccessTasks?.map { it.id })
        assertFalse(repository.byId("reminder")!!.completed)
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        assertTrue(shadowOf(alarmManager).scheduledAlarms.isNotEmpty())
    }

    @Test
    fun oldReceiptCannotWriteAfterAWorkspaceSwitch() = runBlocking {
        val repository = TaskRepository(context, "completion-switch-${System.nanoTime()}.db")
        val commands = TaskCommandCoordinator(context, repository)
        val generation = TaskWorkspace.generation.value
        val task = Task(id = "a", title = "任务 A", projectId = "inbox")
        repository.save(task)
        val receipt = requireNotNull(commands.toggleCompletion(task, generation).undoTask)

        TaskWorkspace.clear { }
        var rejected = 0
        assertNull(undoCompletedTask(commands, receipt, generation) { rejected += 1 })
        assertEquals(1, rejected)
        assertTrue(repository.byId("a")!!.completed)
    }
}
