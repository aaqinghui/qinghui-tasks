package com.qinghui.tasks.data

import com.qinghui.tasks.sync.taskFromHttp
import com.qinghui.tasks.sync.toHttpJson
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class TrashSyncJsonTest {
    @Test
    fun purgedTombstoneRoundTripsThroughHttpJson() {
        val deletedAt = 1_796_000_000_000L
        val purgedAt = deletedAt + 1_000
        val task = Task(
            id = "trash-json",
            title = "回收站任务",
            deleted = true,
            deletedAt = deletedAt,
            purgedAt = purgedAt,
            dirty = false,
        )
        val restored = taskFromHttp(
            task.toHttpJson(null).put("deletedAt", deletedAt.toTaskInstant()),
            42,
        )
        assertTrue(restored.deleted)
        assertEquals(deletedAt, restored.deletedAt)
        assertEquals(purgedAt, restored.purgedAt)
    }
}
