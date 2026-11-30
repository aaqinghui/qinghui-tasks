package com.qinghui.tasks

import com.qinghui.tasks.data.Task
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class TaskCompletionTransitionTest {
    private fun task(id: String) = Task(id = id, title = id)

    @Test
    fun completionSnapshotKeepsTheRowAtItsCurrentPlace() {
        val source = listOf(task("a"), task("b"), task("c"))
        val snapshot = completionSnapshot(source[1], source, TaskCompletionSection.Active)

        val merged = mergeCompletionSnapshots(source, listOf(snapshot), TaskCompletionSection.Active)

        assertEquals(listOf("a", "b", "c"), merged.map { it.id })
        assertTrue(merged[1].completed)
    }

    @Test
    fun snapshotRemainsAnchoredAfterTheCompletedTaskLeavesTheSource() {
        val source = listOf(task("a"), task("b"), task("c"))
        val snapshot = completionSnapshot(source[1], source, TaskCompletionSection.Active)
        val refreshed = source.filterNot { it.id == "b" }

        val merged = mergeCompletionSnapshots(refreshed, listOf(snapshot), TaskCompletionSection.Active)

        assertEquals(listOf("a", "b", "c"), merged.map { it.id })
    }

    @Test
    fun adjacentSnapshotsKeepTheirOriginalOrder() {
        val source = listOf(task("a"), task("b"), task("c"), task("d"))
        val snapshots = listOf(
            completionSnapshot(source[0], source, TaskCompletionSection.Active),
            completionSnapshot(source[1], source, TaskCompletionSection.Active),
        )
        val refreshed = source.filterNot { it.id == "a" || it.id == "b" }

        val merged = mergeCompletionSnapshots(refreshed, snapshots, TaskCompletionSection.Active)

        assertEquals(listOf("a", "b", "c", "d"), merged.map { it.id })
    }

    @Test
    fun completedSectionWaitsUntilTheSnapshotLeaves() {
        val source = listOf(task("a"), task("b"))
        val snapshot = completionSnapshot(source[1], source, TaskCompletionSection.Active)
        val refreshed = source.filterNot { it.id == "b" }.map { it.copy(completed = true) }

        assertEquals(listOf("a"), withoutCompletionSnapshots(refreshed, listOf(snapshot)).map { it.id })
    }

    @Test
    fun overdueAndActiveSnapshotsDoNotLeakAcrossSections() {
        val overdue = listOf(task("old"))
        val active = listOf(task("today"))
        val overdueSnapshot = completionSnapshot(overdue[0], overdue, TaskCompletionSection.Overdue)
        val activeSnapshot = completionSnapshot(active[0], active, TaskCompletionSection.Active)

        val mergedOverdue = mergeCompletionSnapshots(emptyList(), listOf(overdueSnapshot, activeSnapshot), TaskCompletionSection.Overdue)
        val mergedActive = mergeCompletionSnapshots(emptyList(), listOf(overdueSnapshot, activeSnapshot), TaskCompletionSection.Active)

        assertEquals(listOf("old"), mergedOverdue.map { it.id })
        assertEquals(listOf("today"), mergedActive.map { it.id })
    }

    @Test
    fun selectionAndCompletedTasksDoNotStartCompletionTransitions() {
        val source = listOf(task("a"), task("b"))
        val pending = listOf(completionSnapshot(source[0], source, TaskCompletionSection.Active))

        assertTrue(shouldStartCompletionTransition(false, source[1], pending))
        assertEquals(false, shouldStartCompletionTransition(true, source[1], pending))
        assertEquals(false, shouldStartCompletionTransition(false, pending[0].task, emptyList()))
        assertEquals(false, shouldStartCompletionTransition(false, source[0], pending))
    }

    @Test
    fun completionSnapshotWaitsForRefreshedDataButTimesOut() {
        val source = listOf(task("a"), task("b"))
        val refreshed = listOf(task("a"))

        assertEquals(
            false,
            shouldReleaseCompletionSnapshot("b", source, emptyList(), elapsedMillis = 420, holdMillis = 420, timeoutMillis = 3000),
        )
        assertEquals(
            true,
            shouldReleaseCompletionSnapshot("b", refreshed, emptyList(), elapsedMillis = 470, holdMillis = 420, timeoutMillis = 3000),
        )
        assertEquals(
            true,
            shouldReleaseCompletionSnapshot("b", source, emptyList(), elapsedMillis = 3000, holdMillis = 420, timeoutMillis = 3000),
        )
    }

    @Test
    fun reducedMotionCanReleaseAsSoonAsDataRefreshes() {
        assertEquals(
            true,
            shouldReleaseCompletionSnapshot("a", emptyList(), emptyList(), elapsedMillis = 0, holdMillis = 0, timeoutMillis = 3000),
        )
    }
}
