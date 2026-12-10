package com.qinghui.tasks.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Test

class TagTombstoneBackupTest {
    @Test
    fun tagTombstoneRoundTripsWithTimestamp() {
        val tombstone = BackupOrganizerEntry(
            kind = "tag",
            id = "tag_removed",
            data = """{"projectId":"work","name":"旧标签","color":"#123456","deleted":true}""",
            updatedAt = 1234L,
        )
        val bytes = TaskBackup.encode(
            tasks = emptyList(),
            categories = emptyList(),
            projects = emptyList(),
            kanbanStatuses = emptyList(),
            projectFolders = emptyList(),
            organizer = listOf(tombstone),
        )

        val decoded = TaskBackup.decode(bytes).organizer.single { it.kind == "tag" }

        assertEquals("tag_removed", decoded.id)
        assertEquals(1234L, decoded.updatedAt)
        assertNotNull(decoded.data)
    }
}
