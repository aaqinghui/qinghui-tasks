package com.qinghui.tasks

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class SettingsNavigationStateTest {
    @Test
    fun settingsSubpagesPopInReverseOrder() {
        var state = SettingsNavigationState()

        state = state.reduce(SettingsNavigationAction.OpenSettings)
        assertEquals(listOf(SettingsDestination.Root), state.stack)
        assertTrue(state.rootVisible)

        state = state.reduce(SettingsNavigationAction.OpenSyncAndBackup)
        assertEquals(
            listOf(SettingsDestination.Root, SettingsDestination.SyncAndBackup),
            state.stack,
        )
        assertTrue(state.syncPanelVisible)

        state = state.reduce(SettingsNavigationAction.OpenHttpServer)
        assertEquals(
            listOf(
                SettingsDestination.Root,
                SettingsDestination.SyncAndBackup,
                SettingsDestination.HttpServer,
            ),
            state.stack,
        )
        assertTrue(state.httpServerVisible)

        state = state.reduce(SettingsNavigationAction.Back)
        assertEquals(
            listOf(SettingsDestination.Root, SettingsDestination.SyncAndBackup),
            state.stack,
        )
        state = state.reduce(SettingsNavigationAction.Back)
        assertEquals(listOf(SettingsDestination.Root), state.stack)
        state = state.reduce(SettingsNavigationAction.Back)
        assertFalse(state.isOpen)
    }

    @Test
    fun closingSettingsClearsChildrenAndReturnsToMainShell() {
        val child = SettingsNavigationState()
            .reduce(SettingsNavigationAction.OpenSettings)
            .reduce(SettingsNavigationAction.OpenSyncAndBackup)
            .reduce(SettingsNavigationAction.OpenS3)

        val closed = child.reduce(SettingsNavigationAction.CloseSettings)

        assertFalse(closed.isOpen)
        assertEquals(null, closed.current)
    }

    @Test
    fun externalCalendarsReturnToRootSettings() {
        val external = SettingsNavigationState()
            .reduce(SettingsNavigationAction.OpenSettings)
            .reduce(SettingsNavigationAction.OpenExternalCalendars)

        assertTrue(external.externalCalendarsVisible)
        assertTrue(external.rootVisible)
        assertEquals(
            listOf(SettingsDestination.Root, SettingsDestination.ExternalCalendars),
            external.stack,
        )
        assertEquals(
            listOf(SettingsDestination.Root),
            external.reduce(SettingsNavigationAction.Back).stack,
        )
    }

    @Test
    fun oneTimeSyncEventsOnlyCloseMatchingChild() {
        val http = SettingsNavigationState()
            .reduce(SettingsNavigationAction.OpenSettings)
            .reduce(SettingsNavigationAction.OpenSyncAndBackup)
            .reduce(SettingsNavigationAction.OpenHttpServer)

        assertEquals(
            http.stack,
            http.reduce(SettingsNavigationAction.ConflictQueueCleared).stack,
        )
        assertEquals(
            listOf(SettingsDestination.Root, SettingsDestination.SyncAndBackup),
            http.reduce(SettingsNavigationAction.HttpAuthenticationCompleted).stack,
        )

        val conflicts = SettingsNavigationState()
            .reduce(SettingsNavigationAction.OpenSettings)
            .reduce(SettingsNavigationAction.OpenSyncAndBackup)
            .reduce(SettingsNavigationAction.OpenConflicts)

        assertEquals(
            conflicts.stack,
            conflicts.reduce(SettingsNavigationAction.HttpAuthenticationCompleted).stack,
        )
        assertEquals(
            listOf(SettingsDestination.Root, SettingsDestination.SyncAndBackup),
            conflicts.reduce(SettingsNavigationAction.ConflictQueueCleared).stack,
        )
    }

    @Test
    fun invalidChildNavigationKeepsCurrentDestination() {
        val closed = SettingsNavigationState()
        assertEquals(
            closed,
            closed.reduce(SettingsNavigationAction.OpenHttpServer),
        )

        val root = closed.reduce(SettingsNavigationAction.OpenSettings)
        assertEquals(
            root,
            root.reduce(SettingsNavigationAction.OpenS3),
        )

        val external = root.reduce(SettingsNavigationAction.OpenExternalCalendars)
        assertEquals(
            external,
            external.reduce(SettingsNavigationAction.OpenSyncAndBackup),
        )
        assertEquals(
            root,
            root.reduce(SettingsNavigationAction.OpenSettings),
        )
    }

    @Test
    fun restoredNavigationOnlyAcceptsKnownPaths() {
        assertEquals(
            SettingsNavigationState(
                listOf(
                    SettingsDestination.Root,
                    SettingsDestination.SyncAndBackup,
                    SettingsDestination.HttpServer,
                ),
            ),
            restoredSettingsNavigation(
                listOf("Root", "SyncAndBackup", "HttpServer"),
            ),
        )
        assertEquals(
            SettingsNavigationState(listOf(SettingsDestination.Root)),
            restoredSettingsNavigation(listOf("Root", "RemovedPage")),
        )
        assertEquals(
            SettingsNavigationState(),
            restoredSettingsNavigation(listOf("SyncAndBackup")),
        )
    }

    @Test
    fun bothHomeEntrancesRestoreTheirOwnParentAfterNestedNavigation() {
        for (profile in listOf(false, true)) {
            val home = if (profile) SettingsNavigationState() else SettingsNavigationState().reduce(SettingsNavigationAction.OpenSettings)
            val sync = home.reduce(SettingsNavigationAction.OpenHomeItem(SettingsDestination.SyncAndBackup, fromProfile = profile))
            val http = sync.reduce(SettingsNavigationAction.OpenHttpServer)
            assertEquals(http, restoredSettingsNavigation(http.stack.map { it.name }))
            assertEquals(sync, http.reduce(SettingsNavigationAction.Back))
            assertEquals(home, sync.reduce(SettingsNavigationAction.Back))
            val account = home.reduce(SettingsNavigationAction.OpenHomeItem(SettingsDestination.HttpServer, fromProfile = profile))
            assertEquals(home, account.reduce(SettingsNavigationAction.HttpAuthenticationCompleted))
        }
    }
}
