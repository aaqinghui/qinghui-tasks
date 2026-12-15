package com.qinghui.tasks

import android.database.sqlite.SQLiteException
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskScreenData
import com.qinghui.tasks.data.TaskWorkspace
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class TaskListReadFeedbackTest {
    @Test
    fun failureDoesNotMeanEmptyAndRetryKeepsTheLastGoodSnapshot() = runBlocking {
        val screen = TaskScreenState(TaskWorkspace.generation.value)
        val task = Task(id = "a", title = "已有任务")
        val snapshot = TaskScreenData(
            tasks = listOf(task), conflicts = emptyList(), categories = emptyList(),
            folders = emptyList(), filters = emptyList(), hiddenKeys = emptySet(),
            projects = emptyList(), kanbanStatuses = emptyList(),
        )
        assertFalse(screen.loaded)
        assertFalse(screen.readFailed)
        assertFalse(screen.reload {
            assertTrue(screen.refreshing)
            throw SQLiteException("第一次读取失败")
        })
        assertFalse(screen.loaded)
        assertTrue(screen.readFailed)
        assertFalse(screen.refreshing)

        assertTrue(screen.reload { snapshot })
        assertTrue(screen.loaded)
        assertFalse(screen.readFailed)
        assertEquals(listOf(task), screen.tasks)
        assertFalse(screen.reload { throw SQLiteException("刷新失败") })
        assertTrue(screen.loaded)
        assertTrue(screen.readFailed)
        assertEquals(listOf(task), screen.tasks)

        assertTrue(screen.reload { snapshot.copy(tasks = emptyList()) })
        assertTrue(screen.loaded)
        assertFalse(screen.readFailed)
        assertTrue(screen.tasks.isEmpty())
    }
}
