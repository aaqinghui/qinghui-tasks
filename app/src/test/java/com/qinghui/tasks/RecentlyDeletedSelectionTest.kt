package com.qinghui.tasks

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class RecentlyDeletedSelectionTest {
    @Test
    fun startEntersSelectionWithoutSelectingRows() {
        val state = RecentlyDeletedSelection().start()

        assertTrue(state.active)
        assertEquals(0, state.count)
    }

    @Test
    fun toggleAddsAndRemovesOnlyWhileActive() {
        val inactive = RecentlyDeletedSelection()
        assertEquals(inactive, inactive.toggle("a"))

        val state = inactive.start().toggle("a").toggle("b").toggle("a")

        assertTrue(state.active)
        assertEquals(setOf("b"), state.ids)
    }

    @Test
    fun toggleAllSelectsEverythingThenClears() {
        val ids = listOf("a", "b", "c")
        val selected = RecentlyDeletedSelection().start().toggleAll(ids)

        assertTrue(selected.allSelected(ids))
        assertEquals(3, selected.count)

        val cleared = selected.toggleAll(ids)

        assertFalse(cleared.allSelected(ids))
        assertEquals(0, cleared.count)
    }

    @Test
    fun toggleAllMakesPartiallySelectedRowsFullySelected() {
        val selected = RecentlyDeletedSelection().start().toggle("a").toggleAll(listOf("a", "b"))

        assertEquals(setOf("a", "b"), selected.ids)
    }

    @Test
    fun selectedIdsIgnoreRowsThatLeftTheTrash() {
        val state = RecentlyDeletedSelection().start().toggle("a").toggle("b")

        assertEquals(setOf("a"), state.selectedIds(listOf("a", "c")))
        assertFalse(state.allSelected(listOf("a", "c")))
    }

    @Test
    fun exitClearsSelection() {
        val state = RecentlyDeletedSelection().start().toggle("a").exit()

        assertFalse(state.active)
        assertEquals(0, state.count)
    }
}
