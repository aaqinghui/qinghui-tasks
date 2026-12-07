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
    fun assistantTabMapsToTheAssistantMainSection() {
        assertEquals(MainSection.Assistant, MainTabId.Assistant.toMainSection())
        assertEquals(
            listOf(MainSection.Tasks, MainSection.Assistant),
            visibleMainSections(listOf(MainTabId.Tasks, MainTabId.Assistant)),
        )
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
    fun taskHomeDelegatesBackToTheSystemInEveryBottomBarOrder() {
        val home = ShellBackState(
            showCompletedTasks = false, settingsNavigation = SettingsNavigationState(),
            showManagement = false, searchOpen = false, drawerVisible = false,
            mainSection = MainSection.Tasks, rootMainSection = MainSection.Tasks,
        )
        for (first in MainSection.entries) {
            assertFalse(home.copy(rootMainSection = first).hasNestedNavigation)
        }
        assertEquals(ShellBackAction.CloseSearch, home.copy(searchOpen = true).backAction)
        assertEquals(ShellBackAction.CloseDrawer, home.copy(drawerVisible = true).backAction)
        assertEquals(ShellBackAction.CloseCompletedTasks, home.copy(showCompletedTasks = true).backAction)
        assertEquals(ShellBackAction.ReturnToFilterManager, home.copy(taskOpenedFromFilterManager = true).backAction)
        val visible = listOf(MainSection.Calendar)
        assertEquals(MainSection.Tasks, normalizedMainSection(MainSection.Tasks, visible, drawerHomeSelected = true))
        assertEquals(MainSection.Calendar, normalizedMainSection(MainSection.Tasks, visible))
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
        )

        assertEquals(ShellBackAction.NavigateSettingsBack, state.backAction)
        assertTrue(state.hasNestedNavigation)
    }
}
