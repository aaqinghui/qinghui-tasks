package com.qinghui.tasks.sync

import com.qinghui.tasks.data.Task
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class HttpTrashMergeTest {
    @Test
    fun newServerAcknowledgementClearsPurgeDirty() {
        val purgedAt = 1_796_000_000_000L
        val merged = mergeRemoteTrashDeletion(
            base = Task(id = "purged", title = "已删除", deleted = true, purgedAt = purgedAt, dirty = true),
            remotePurgedAt = purgedAt,
            remoteKnowsPurge = true,
        )
        assertEquals(purgedAt, merged.purgedAt)
        assertFalse(merged.dirty)
    }

    @Test
    fun newServerWithoutPurgeKeepsRetrying() {
        val purgedAt = 1_796_000_000_000L
        val merged = mergeRemoteTrashDeletion(
            base = Task(id = "purged", title = "已删除", deleted = true, purgedAt = purgedAt, dirty = true),
            remotePurgedAt = null,
            remoteKnowsPurge = true,
        )
        assertEquals(purgedAt, merged.purgedAt)
        assertTrue(merged.dirty)
    }

    @Test
    fun oldServerDeleteAcknowledgementDoesNotStayDirty() {
        val purgedAt = 1_796_000_000_000L
        val merged = mergeRemoteTrashDeletion(
            base = Task(id = "purged", title = "已删除", deleted = true, purgedAt = purgedAt, dirty = true),
            remotePurgedAt = null,
            remoteKnowsPurge = false,
        )
        assertEquals(purgedAt, merged.purgedAt)
        assertFalse(merged.dirty)
    }

    @Test
    fun ordinaryPendingDeleteIsAcknowledgedWithoutPurgeMarker() {
        val merged = mergeRemoteTrashDeletion(
            base = Task(id = "deleted", title = "最近删除", deleted = true, dirty = true),
            remotePurgedAt = null,
            remoteKnowsPurge = false,
        )
        assertNull(merged.purgedAt)
        assertFalse(merged.dirty)
    }

    @Test
    fun remotePurgeClearsDirtyWhenLocalCopyIsClean() {
        val remotePurgedAt = 1_796_000_000_000L
        val merged = mergeRemoteTrashDeletion(
            base = Task(id = "deleted", title = "最近删除", deleted = true, dirty = false),
            remotePurgedAt = remotePurgedAt,
            remoteKnowsPurge = true,
        )
        assertEquals(remotePurgedAt, merged.purgedAt)
        assertFalse(merged.dirty)
    }
}
