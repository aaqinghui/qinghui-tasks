package com.qinghui.tasks

import android.content.Context
import android.content.ContextWrapper
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.qinghui.tasks.data.TaskFilterCriteria
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.util.UUID

@RunWith(AndroidJUnit4::class)
class SavedFilterStoreTest {
    @Test
    fun renamingAndChangingRulesPreservesIdentityVisibilityAndNewerVersions() {
        val base = InstrumentationRegistry.getInstrumentation().targetContext
        val file = "filter-test-${UUID.randomUUID()}"
        val isolated = object : ContextWrapper(base) {
            override fun getApplicationContext(): Context = this
            override fun getSharedPreferences(name: String, mode: Int) = base.getSharedPreferences(file, mode)
        }
        try {
            val store = TaskFilterStore(isolated)
            val initial = requireNotNull(store.storeDefinition(null, "生活", TaskFilterCriteria(priority = "high")))
            val customKey = customTaskFilterKey(initial.id)
            store.setVisible(customKey, false)
            store.setVisible("system:today", false)
            val other = TaskFilterStore(isolated)
            val edited = requireNotNull(other.storeDefinition(initial, "本周生活", initial.criteria.copy(priority = "low")))
            assertEquals(initial.id, edited.id)
            assertEquals(initial.version + 1, edited.version)
            assertNull(store.storeDefinition(initial, "旧编辑", initial.criteria))
            store.merge(listOf(initial))
            assertEquals(listOf(edited), store.all())
            assertEquals(setOf(customKey, "system:today"), other.hiddenKeys())
            other.setVisible(customKey, true)
            assertEquals(setOf("system:today"), store.hiddenKeys())
            store.delete(edited)
            store.merge(listOf(edited))
            assertTrue(store.all().isEmpty())
            assertTrue(store.all(includeDeleted = true).single().deleted)
        } finally {
            base.deleteSharedPreferences(file)
        }
    }
}
