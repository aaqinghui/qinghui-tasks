package com.qinghui.tasks.sync

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import com.qinghui.tasks.TaskFilterStore
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskFilterCriteria
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskDatabase
import kotlinx.coroutines.runBlocking
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class MetadataReceiptTest {
    private val context: Context = ApplicationProvider.getApplicationContext()

    @Test fun sparseDeleteEchoCannotResurrectAnUnnamedTask() {
        TaskDatabase(context).use { db ->
            db.save(Task(id = "t", title = "original", deleted = true, deletedAt = 100,
                dirty = true, serverVersion = 1, localVersion = 2))
            val page = JSONArray("""[{"revision":3,"entityType":"task","entityId":"t","operation":"delete",
                "entity":{"version":2,"updatedBy":"fixture"}}]""")
            runBlocking { HttpSyncClient(context).applyPulledChanges(page, "fixture") }
            val saved = requireNotNull(db.byId("t"))
            assertTrue(saved.deleted)
            assertFalse(saved.dirty)
            assertEquals("original", saved.title)
            assertEquals(100L, saved.deletedAt)
        }
    }

    @Test fun categoryEditDuringHttpWriteStaysPendingAndSurvivesStaleS3Merge() {
        val store = TaskCategoryStore(context)
        val sent = listOf(TaskCategory("id", "sent", "#123456", updatedAt = 10))
        val edited = listOf(sent.single().copy(name = "edited", updatedAt = 11))
        store.save(sent, markDirty = true)
        val sync = HttpCategorySync(store, "fixture") { _, _ ->
            store.save(edited, markDirty = true)
            JSONObject("""{"entity":{"kind":"category","id":"id","modifiedAt":12,"version":1}}""")
        }
        assertThrows(IllegalStateException::class.java) { sync.push(JSONObject()) }
        assertThrows(IllegalStateException::class.java) { store.acknowledge(sent, sent) }
        assertTrue(store.hasPendingEdits())
        assertEquals(edited.single().copy(updatedAt = 13), store.all().single())
        val metadata = JSONObject("""{"categories":[{"id":"id","name":"sent","updatedAt":12,"version":1}]}""")
        val retry = HttpCategorySync(store, "fixture") { _, body ->
            assertEquals("edited", body.getJSONObject("data").getString("name"))
            JSONObject("""{"entity":{"kind":"category","id":"id","modifiedAt":14,"version":2}}""")
        }
        assertEquals(1, retry.push(metadata))
        assertEquals("edited", store.all().single().name)
        assertFalse(store.hasPendingEdits())
    }

    @Test fun incompleteOrStaleFilterReceiptCannotClearDeletion() {
        val store = TaskFilterStore(context)
        val row = requireNotNull(store.storeDefinition(null, "test", TaskFilterCriteria()))
        val sent = store.all(true)
        assertThrows(IllegalStateException::class.java) { store.acknowledge(sent, emptyList()) }
        store.delete(row)
        assertThrows(IllegalStateException::class.java) { store.acknowledge(sent, sent) }
        assertTrue(store.hasPendingEdits())
        val deleted = store.all(true)
        assertTrue(deleted.single().deleted)
        store.acknowledge(deleted, deleted)
        assertFalse(store.hasPendingEdits())
    }
}
