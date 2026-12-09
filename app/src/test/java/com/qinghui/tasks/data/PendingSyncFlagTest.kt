package com.qinghui.tasks.data

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class PendingSyncFlagTest {
    @Test
    fun marksDirtyUntilSyncedAndIgnoresRedundantWrites() {
        var stored = false
        var writes = 0
        val flag = PendingSyncFlag(read = { stored }, write = { value -> stored = value; writes++ })

        assertFalse(flag.isPending())
        flag.markSynced()
        assertFalse(flag.isPending())
        assertTrue(writes == 0)

        flag.markDirty()
        assertTrue(flag.isPending())
        flag.markDirty()
        assertTrue(flag.isPending())
        assertTrue(writes == 1)

        flag.markSynced()
        assertFalse(flag.isPending())
        assertTrue(writes == 2)
    }
}
