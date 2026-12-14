package com.qinghui.tasks.data

import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class PullTransactionTest {
    @Test fun concurrentEditRollsBackWholeHttpPageButPreservesS3Merge() {
        TaskDatabase(ApplicationProvider.getApplicationContext(), "pull-test.db").use { db ->
            db.save(Task(id = "b", title = "before"))
            val observed = requireNotNull(db.byId("b"))
            db.save(observed.copy(title = "edited"))
            val page = listOf(Task(id = "a", title = "first"), observed.copy(title = "remote"))
            assertThrows(IllegalStateException::class.java) {
                db.applySyncResult(page, listOf(observed), emptySet(), requireCompletePage = true)
            }
            assertNull(db.byId("a"))
            assertEquals("edited", db.byId("b")?.title)
            db.applySyncResult(page, listOf(observed), emptySet())
            assertEquals("first", db.byId("a")?.title)
            assertEquals("edited", db.byId("b")?.title)
        }
    }
}
