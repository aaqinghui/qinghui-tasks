package com.qinghui.tasks.data

import com.qinghui.tasks.interaction.QhInteractionRules
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class TrashLifecycleTest {
    @Test
    fun retentionOptionsShareTheDefaultAndKnownDays() {
        assertEquals(listOf(7, 30, 90, 0), QhInteractionRules.trashRetentionDays)
        assertEquals(30, normalizeTrashRetentionDays(30))
        assertEquals(30, normalizeTrashRetentionDays(12))
        assertEquals(0, normalizeTrashRetentionDays(0))
    }

    @Test
    fun foreverNeverExpires() {
        assertNull(trashRetentionCutoff(1_800_000_000_000L, 0))
        assertFalse(isTrashExpired(1L, 1L, 1_800_000_000_000L, 0))
    }

    @Test
    fun cutoffUsesDeletionTimeAndFallsBackToUpdatedTime() {
        val now = 1_800_000_000_000L
        val cutoff = requireNotNull(trashRetentionCutoff(now, 30))
        assertTrue(isTrashExpired(cutoff, cutoff, now, 30))
        assertFalse(isTrashExpired(cutoff + 1, cutoff + 1, now, 30))
        assertTrue(isTrashExpired(null, cutoff - 1, now, 30))
        assertFalse(isTrashExpired(null, cutoff + 1, now, 30))
    }
}
