package com.qinghui.tasks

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
