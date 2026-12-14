package com.qinghui.tasks.sync

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import com.qinghui.tasks.TaskFilterStore
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskFilterCriteria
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
        assertEquals(edited, store.all())
        store.acknowledge(edited, edited)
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
