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
            showSettingsPage = true,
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
            ShellBackAction.CloseSettings,
            base.copy(showCompletedTasks = false).backAction,
        )
        assertEquals(
            ShellBackAction.CloseManagement,
            base.copy(showCompletedTasks = false, showSettingsPage = false).backAction,
        )
        assertEquals(
            ShellBackAction.CloseSearch,
            base.copy(showCompletedTasks = false, showSettingsPage = false, showManagement = false).backAction,
        )
        assertEquals(
            ShellBackAction.CloseDrawer,
            base.copy(
                showCompletedTasks = false,
                showSettingsPage = false,
                showManagement = false,
                searchOpen = false,
            ).backAction,
        )
        assertEquals(
            ShellBackAction.ReturnToRootSection,
            base.copy(
                showCompletedTasks = false,
                showSettingsPage = false,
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
            showSettingsPage = false,
            showManagement = false,
            searchOpen = false,
            drawerVisible = false,
            mainSection = MainSection.Tasks,
            rootMainSection = MainSection.Tasks,
            taskTab = TaskTab.Inbox,
        )

        assertTrue(inbox.canResetTaskTab)
        assertEquals(ShellBackAction.ResetTaskTab, inbox.backAction)
        assertEquals(ShellBackAction.ResetTaskTab, inbox.copy(taskTab = TaskTab.Lists).backAction)
        assertFalse(inbox.copy(taskTab = TaskTab.Today).hasNestedNavigation)
        assertFalse(inbox.copy(mainSection = MainSection.Matrix).canResetTaskTab)
    }
}
