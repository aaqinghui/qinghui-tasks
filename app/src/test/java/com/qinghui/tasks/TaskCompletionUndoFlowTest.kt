package com.qinghui.tasks

import android.content.Context
import androidx.compose.material3.SnackbarHostState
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
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * Runs the real page-state read gate against a pausable local store. The sequence mirrors
 * MainActivity: complete A, receive two change notifications, undo once, then release the
 * stale read. No test uses a delay; every step is ordered by a gate.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class TaskCompletionUndoFlowTest {
    private val context: Context = ApplicationProvider.getApplicationContext()

    @Test
    fun staleReadCannotReplayUndoOrPublishAcrossAccounts() = runBlocking {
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
        assertEquals(1, screen.tasks.count { !it.completed })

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

        val completed = commands.toggleCompletion(task, screen.tasks)
        val receipt = requireNotNull(completed.undoTask)
        assertEquals(1, repository.byId("a")!!.localVersion)

        // Two TaskEvents broadcasts (or a sync echo) request a refresh during the stalled read.
        val notifications = List(2) { launch { screen.reload { repository.loadScreenData(projects, statuses) } } }
        var undoWrites = 0
        var undoTask: Task? = null
        undoCompletedTask(repository, SnackbarHostState(), receipt) { completedTask ->
            undoWrites += 1
            undoTask = completedTask
        }
        assertEquals(1, undoWrites)
        commands.toggleCompletion(requireNotNull(undoTask), screen.tasks)
        val afterUndo = launch { screen.reload { repository.loadScreenData(projects, statuses) } }

        // Replaying the same snackbar after the undo write must be rejected by localVersion.
        assertFalse(canApplyCompletionUndo(receipt, repository.byId("a")))

        gate.complete(Unit)
        (listOf(staleRead) + notifications + afterUndo).forEach { it.join() }

        assertEquals(listOf("a"), screen.tasks.map { it.id })
        assertEquals(1, screen.tasks.size)
        assertEquals(1, screen.tasks.count { !it.completed })
        assertEquals(0, screen.tasks.count { it.completed })
        assertEquals(1, undoWrites)
        assertFalse(repository.byId("a")!!.completed)

        // A later notification only re-reads; it never re-applies the one-shot undo.
        assertTrue(screen.reload { repository.loadScreenData(projects, statuses) })
        assertEquals(1, undoWrites)
        assertFalse(repository.byId("a")!!.completed)

        // A read that began for the old account must not publish after the switch.
        val switchGate = CompletableDeferred<Unit>()
        val switchStarted = CompletableDeferred<Unit>()
        val oldRead = launch {
            screen.reload {
                val snapshot = repository.loadScreenData(projects, statuses)
                switchStarted.complete(Unit)
                switchGate.await()
                snapshot
            }
        }
        switchStarted.await()
        TaskWorkspace.clear { }
        switchGate.complete(Unit)
        oldRead.join()

        assertFalse(screen.reload { error("old account read must not run") })
        assertEquals(1, screen.tasks.size)
        assertFalse(screen.tasks.single().completed)
    }
}
