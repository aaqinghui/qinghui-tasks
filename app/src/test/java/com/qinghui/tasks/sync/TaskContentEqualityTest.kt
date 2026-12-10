package com.qinghui.tasks.sync

import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.sameTaskContent
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class TaskContentEqualityTest {
    private val base = Task(
        id = "task",
        title = "写周报",
        dueDate = "2026-12-10",
        updatedAt = 100L,
        createdAt = "2026-12-01T00:00:00Z",
    )

    @Test
    fun syncBookkeepingDoesNotCreateAConflict() {
        val local = base.copy(
            dirty = true,
            localVersion = 3L,
            updatedBy = "phone-a",
            serverVersion = 2L,
            serverRevision = 9L,
            remoteJson = """{"version":2}""",
            baselineJson = """{"version":2}""",
            httpRemoteJson = """{"version":2}""",
            httpConflictRemoteJson = """{"version":3}""",
        )
        val remote = base.copy(
            localVersion = 8L,
            updatedBy = "phone-b",
            updatedAt = 999L,
            serverVersion = 7L,
            serverRevision = 12L,
        )

        assertTrue(sameTaskContent(local, remote))
        assertFalse(sameTaskContent(local, remote.copy(title = "另一份周报")))
    }
}
