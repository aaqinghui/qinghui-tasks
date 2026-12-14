package com.qinghui.tasks

import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskWorkspace
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import org.junit.Assert.*
import org.junit.Test

class TaskScreenRefreshTest {
    @Test fun overlappingReadsPublishOnlyTheFreshBatch() = runBlocking {
        val gate = TaskScreenRefresh(1)
        val seen = mutableListOf<Int>()
        var reads = 0
        suspend fun reload() {
            gate.refresh({ 1 }, {
                val value = ++reads
                if (value == 1) repeat(3) { launch(start = CoroutineStart.UNDISPATCHED) { reload() } }
                value
            }) { seen.add(it) }
        }
        reload()
        coroutineContext[kotlinx.coroutines.Job]!!.children.toList().forEach { it.join() }
        assertEquals(listOf(2), seen)
    }

    @Test fun metadataEditDuringReadForcesFreshData() = runBlocking {
        val gate = TaskScreenRefresh(1)
        var reads = 0
        assertTrue(gate.refresh({ 1 }, {
            if (++reads == 1) gate.invalidate()
            reads
        }) { assertEquals(2, it) })
    }

    @Test fun accountSwitchDropsReadAndRejectsOldCallback() = runBlocking {
        val gate = TaskScreenRefresh(1)
        var generation = 1L
        assertFalse(gate.refresh({ generation }, { generation++ }) { fail() })
        assertFalse(gate.refresh({ generation }, { fail() }) { fail() })
    }

    @Test fun conflictQueryCannotOverwriteANewerResultOrOpenForOldAccount() = runBlocking {
        val generation = TaskWorkspace.generation.value
        val state = TaskScreenState(generation)
        val fresh = Task(id = "new", title = "new")
        assertFalse(state.reloadConflicts {
            assertTrue(state.reloadConflicts { listOf(fresh) })
            emptyList()
        })
        assertEquals(listOf(fresh), state.conflicts)
        assertFalse(TaskScreenState(generation - 1).reloadConflicts { error("stale") })
    }

    @Test fun failedReadLeavesPriorResultAndAllowsRetry() = runBlocking {
        val gate = TaskScreenRefresh(1)
        var seen = 1
        val failed = runCatching { gate.refresh<Int>({ 1 }, { error("read") }) { seen = it } }
        assertTrue(failed.isFailure)
        assertEquals(1, seen)
        assertTrue(gate.refresh({ 1 }, { 2 }) { seen = it })
        assertEquals(2, seen)
    }
}
