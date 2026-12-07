package com.qinghui.tasks

internal enum class MainSection(val title: String, val page: Int) {
    Tasks("任务", 0),
    Matrix("矩阵", 1),
    Calendar("日历", 2),
    Profile("我的", 3),
    Assistant("助手", 4),
}

internal val mainTaskTabs = setOf(TaskTab.Inbox, TaskTab.Today, TaskTab.Upcoming, TaskTab.Lists)

internal fun restoredTaskTab(name: String): TaskTab =
    TaskTab.entries.firstOrNull { it.name == name && it in mainTaskTabs } ?: TaskTab.Today

internal fun restoredMainSection(name: String): MainSection =
    MainSection.entries.firstOrNull { it.name == name } ?: MainSection.Tasks

internal fun MainTabId.toMainSection(): MainSection = when (this) {
    MainTabId.Tasks -> MainSection.Tasks
    MainTabId.Matrix -> MainSection.Matrix
    MainTabId.Calendar -> MainSection.Calendar
    MainTabId.Profile -> MainSection.Profile
    MainTabId.Assistant -> MainSection.Assistant
}

internal fun visibleMainSections(mainTabs: List<MainTabId>): List<MainSection> =
    mainTabs.map(MainTabId::toMainSection)

internal fun rootMainSection(visibleSections: List<MainSection>): MainSection =
    visibleSections.firstOrNull() ?: MainSection.Tasks

internal fun normalizedMainSection(
    current: MainSection,
    visibleSections: List<MainSection>,
    drawerHomeSelected: Boolean = false,
): MainSection = if (current in visibleSections || (current == MainSection.Tasks && drawerHomeSelected)) {
    current
} else rootMainSection(visibleSections)

internal enum class ShellBackAction {
    CloseCompletedTasks,
    NavigateSettingsBack,
    CloseManagement,
    CloseSearch,
    CloseDrawer,
    ReturnToFilterManager,
    ReturnToRootSection,
}

internal data class ShellBackState(
    val showCompletedTasks: Boolean,
    val settingsNavigation: SettingsNavigationState,
    val showManagement: Boolean,
    val searchOpen: Boolean,
    val drawerVisible: Boolean,
    val mainSection: MainSection,
    val rootMainSection: MainSection,
    val taskOpenedFromFilterManager: Boolean = false,
) {
    val backAction: ShellBackAction?
        get() = when {
            showCompletedTasks -> ShellBackAction.CloseCompletedTasks
            settingsNavigation.isOpen -> ShellBackAction.NavigateSettingsBack
            showManagement -> ShellBackAction.CloseManagement
            searchOpen -> ShellBackAction.CloseSearch
            drawerVisible -> ShellBackAction.CloseDrawer
            taskOpenedFromFilterManager -> ShellBackAction.ReturnToFilterManager
            mainSection != MainSection.Tasks && mainSection != rootMainSection -> ShellBackAction.ReturnToRootSection
            else -> null
        }

    val hasNestedNavigation: Boolean
        get() = backAction != null
}
