package com.qinghui.tasks

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.qinghui.tasks.data.BackupOrganizerEntry
import com.qinghui.tasks.data.OrganizerKey
import com.qinghui.tasks.data.OrganizerKind
import com.qinghui.tasks.data.ProjectTag
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskBackupPayload
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskDatabase
import com.qinghui.tasks.data.organizerData
import com.qinghui.tasks.data.projectOverlay
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.util.UUID

@RunWith(AndroidJUnit4::class)
class TaskBackupRestoreTest {
    @Test
    fun aLateWriteFailureRollsBackTaskMetadataAndEarlierOrganizerEntries() = withDatabase { db ->
        db.writableDatabase.execSQL(
            """
                CREATE TRIGGER fail_backup_test BEFORE INSERT ON organizer
                WHEN NEW.id = 'fail' BEGIN SELECT RAISE(ABORT, 'fixture failure'); END
            """.trimIndent(),
        )
        val category = TaskCategory("new-category", "Backup", "#5479D4")
        val first = BackupOrganizerEntry(OrganizerKind.ListTemplate.wire, "first", "{}")
        val failure = first.copy(id = "fail")
        val backup = payload().copy(categories = listOf(category), organizer = listOf(first, failure))

        assertTrue(runCatching { db.restoreBackup(backup) }.isFailure)
        assertNull(db.byId("restored-task"))
        assertTrue(db.metadata().categories().none { it.id == category.id })
        assertNull(db.organizer().row(OrganizerKey(OrganizerKind.ListTemplate, first.id)))

        db.writableDatabase.execSQL("DROP TRIGGER fail_backup_test")
        assertEquals(1, db.restoreBackup(backup).importedTasks.size)
        assertEquals(0, db.restoreBackup(backup).importedTasks.size)
    }

    @Test
    fun embeddedTagsRestoreIntoExistingInboxWithoutOverwritingLocalTagsOrTombstones() = withDatabase { db ->
        val inbox = db.metadata().projects().single { it.id == "inbox" }
        val local = ProjectTag(id = "local", name = "Kept local")
        val deleted = ProjectTag(id = "deleted", name = "Do not resurrect")
        val added = ProjectTag(id = "imported", name = "Harmony backup")
        db.metadata().saveProjects(listOf(inbox.copy(tags = listOf(local))))
        db.organizer().edit(OrganizerKey(OrganizerKind.Tag, deleted.id), deleted.organizerData(inbox.id, deleted = true))
        val backup = payload().copy(projects = listOf(inbox.copy(
            name = "Do not overwrite", tags = listOf(local.copy(name = "Old name"), deleted, added),
        )))

        assertEquals(0, db.restoreBackup(backup).projects)
        db.restoreBackup(backup)
        val restored = db.organizer().projectOverlay(db.metadata().projects()).single { it.id == inbox.id }
        assertEquals(inbox.name, restored.name)
        assertEquals(listOf(local, added), restored.tags)
    }

    private fun payload() = TaskBackupPayload(
        exportedAt = "",
        tasks = listOf(Task(id = "restored-task", title = "Restore")),
        categories = emptyList(),
        projects = emptyList(),
        kanbanStatuses = emptyList(),
        projectFolders = emptyList(),
    )

    private fun withDatabase(block: (TaskDatabase) -> Unit) {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val databaseName = "backup-restore-${UUID.randomUUID()}.db"
        try {
            TaskDatabase(context, databaseName).use(block)
        } finally {
            context.deleteDatabase(databaseName)
        }
    }
}
