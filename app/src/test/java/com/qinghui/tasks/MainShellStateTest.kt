package com.qinghui.tasks

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class MainShellStateTest {
    @Test
    fun visibleSectionsKeepConfiguredOrderAndFallbackToRoot() {
        val visible = visibleMainSections(listOf(MainTabId.Calendar, MainTabId.Tasks))

        assertEquals(listOf(MainSection.Calendar, MainSection.Tasks), visible)
        assertEquals(MainSection.Calendar, rootMainSection(visible))
        assertEquals(MainSection.Calendar, normalizedMainSection(MainSection.Matrix, visible))
    }

    @Test
    fun restoredTaskTabRejectsNonTaskMainSections() {
        assertEquals(TaskTab.Inbox, restoredTaskTab("Inbox"))
        assertEquals(TaskTab.Today, restoredTaskTab("Matrix"))
        assertEquals(TaskTab.Today, restoredTaskTab("missing"))
    }

    @Test
    fun backHierarchyClosesOverlayBeforeSectionAndTaskTab() {
        val base = ShellBackState(
            showCompletedTasks = true,
            settingsNavigation = SettingsNavigationState(listOf(SettingsDestination.Root)),
            showManagement = true,
            searchOpen = true,
            drawerVisible = true,
            mainSection = MainSection.Calendar,
            rootMainSection = MainSection.Tasks,
            taskTab = TaskTab.Inbox,
        )

        assertEquals(ShellBackAction.CloseCompletedTasks, base.backAction)
        assertTrue(base.hasNestedNavigation)
        assertEquals(
            ShellBackAction.NavigateSettingsBack,
            base.copy(showCompletedTasks = false).backAction,
        )
        assertEquals(
            ShellBackAction.CloseManagement,
            base.copy(
                showCompletedTasks = false,
                settingsNavigation = SettingsNavigationState(),
            ).backAction,
        )
        assertEquals(
            ShellBackAction.CloseSearch,
            base.copy(
                showCompletedTasks = false,
                settingsNavigation = SettingsNavigationState(),
                showManagement = false,
            ).backAction,
        )
        assertEquals(
            ShellBackAction.CloseDrawer,
            base.copy(
                showCompletedTasks = false,
                settingsNavigation = SettingsNavigationState(),
                showManagement = false,
                searchOpen = false,
            ).backAction,
        )
        assertEquals(
            ShellBackAction.ReturnToRootSection,
            base.copy(
                showCompletedTasks = false,
                settingsNavigation = SettingsNavigationState(),
                showManagement = false,
                searchOpen = false,
                drawerVisible = false,
            ).backAction,
        )
    }

    @Test
    fun rootTaskTabResetsToTodayOnlyWhenNested() {
        val inbox = ShellBackState(
            showCompletedTasks = false,
            settingsNavigation = SettingsNavigationState(),
            showManagement = false,
            searchOpen = false,
            drawerVisible = false,
            mainSection = MainSection.Tasks,
            rootMainSection = MainSection.Tasks,
            taskTab = TaskTab.Inbox,
        )

        val fromDrawer = inbox.copy(taskOpenedFromDrawer = true)
        assertEquals(ShellBackAction.ReturnToDrawer, fromDrawer.backAction)
        assertEquals(ShellBackAction.CloseSearch, fromDrawer.copy(searchOpen = true).backAction)
        assertEquals(ShellBackAction.CloseDrawer, fromDrawer.copy(drawerVisible = true).backAction)

        assertTrue(inbox.canResetTaskTab)
        assertEquals(ShellBackAction.ResetTaskTab, inbox.backAction)
        assertEquals(ShellBackAction.ResetTaskTab, inbox.copy(taskTab = TaskTab.Lists).backAction)
        assertFalse(inbox.copy(taskTab = TaskTab.Today).hasNestedNavigation)
        assertFalse(inbox.copy(mainSection = MainSection.Matrix).canResetTaskTab)
    }

    @Test
    fun settingsBackRunsBeforeManagementSearchAndSectionRestore() {
        val state = ShellBackState(
            showCompletedTasks = false,
            settingsNavigation = SettingsNavigationState(
                listOf(SettingsDestination.Root, SettingsDestination.SyncAndBackup),
            ),
            showManagement = true,
            searchOpen = true,
            drawerVisible = true,
            mainSection = MainSection.Calendar,
            rootMainSection = MainSection.Tasks,
            taskTab = TaskTab.Inbox,
        )

        assertEquals(ShellBackAction.NavigateSettingsBack, state.backAction)
        assertTrue(state.hasNestedNavigation)
    }
}
