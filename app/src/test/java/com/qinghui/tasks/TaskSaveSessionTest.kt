package com.qinghui.tasks

import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.test.junit4.v2.createComposeRule
import com.qinghui.tasks.commands.TaskCommandOutcome
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.runBlocking
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class TaskSaveSessionTest {
    @get:Rule val compose = createComposeRule()

    @Test fun committedQuickAddWaitsForTheReplacementHost() = verifyReplacement(true)
    @Test fun committedEditorSaveWaitsForTheReplacementHost() = verifyReplacement(false)

    private fun verifyReplacement(quick: Boolean) {
        val model = TaskEditorSessionModel()
        val visible = mutableStateOf(true)
        val release = CompletableDeferred<Unit>()
        var writes = 0
        var deliveries = 0
        fun session(): TaskSaveSession {
            val state = model.forWorkspace(1)
            return if (quick) state.quickSave else state.save
        }
        compose.setContent {
            if (visible.value) TaskSaveResult(session(), "失败") { deliveries++ }
        }
        compose.runOnIdle {
            session().submit {
                writes++
                release.await()
                TaskCommandOutcome()
            }
            visible.value = false
        }
        compose.runOnIdle {
            assertEquals(1, writes)
            release.complete(Unit)
        }
        compose.runOnIdle {
            assertTrue(session().ready)
            assertTrue(session().saving)
            session().submit { writes++; TaskCommandOutcome() }
            assertEquals(0, deliveries)
            visible.value = true
        }
        compose.runOnIdle {
            assertEquals(1, writes)
            assertEquals(1, deliveries)
            assertFalse(session().saving)
            assertNull(session().take())
            assertFalse(model.forWorkspace(2).quickSave.ready)
        }
    }

    @Test fun failedWriteKeepsRequestAndAllowsRetry() = runBlocking {
        val state = TaskEditorState(this)
        state.openAt("2026-11-15", "")
        state.save.submit { error("数据库忙") }
        kotlinx.coroutines.yield()
        assertTrue(state.save.take()!!.isFailure)
        assertEquals("2026-11-15", state.request?.date)
        state.save.submit { TaskCommandOutcome() }
        kotlinx.coroutines.yield()
        assertTrue(state.save.take()!!.isSuccess)
    }
}
