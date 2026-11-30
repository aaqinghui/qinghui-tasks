package com.qinghui.tasks

internal enum class SettingsDestination {
    Root,
    Profile,
    MainTabs,
    CalendarDisplay,
    CompletedOptions,
    RecentlyDeletedOptions,
    About,
    Appearance,
    SyncAndBackup,
    HttpServer,
    S3,
    Conflicts,
    ExternalCalendars,
}

internal data class SettingsChildPage(val parent: SettingsDestination, val child: SettingsDestination)

internal val SettingsNavigationState.childPage: SettingsChildPage?
    get() = when (val child = current) {
        SettingsDestination.Appearance, SettingsDestination.MainTabs, SettingsDestination.CalendarDisplay,
        SettingsDestination.CompletedOptions, SettingsDestination.RecentlyDeletedOptions,
        SettingsDestination.ExternalCalendars -> SettingsChildPage(stack.first(), child)
        else -> null
    }

internal sealed interface SettingsNavigationAction {
    data class OpenHomeItem(val destination: SettingsDestination, val fromProfile: Boolean = false) : SettingsNavigationAction
    data object OpenSettings : SettingsNavigationAction
    data object CloseSettings : SettingsNavigationAction
    data object OpenAppearance : SettingsNavigationAction
    data object OpenSyncAndBackup : SettingsNavigationAction
    data object OpenHttpServer : SettingsNavigationAction
    data object OpenS3 : SettingsNavigationAction
    data object OpenConflicts : SettingsNavigationAction
    data object OpenExternalCalendars : SettingsNavigationAction
    data object Back : SettingsNavigationAction
    data object HttpAuthenticationCompleted : SettingsNavigationAction
    data object ConflictQueueCleared : SettingsNavigationAction
}

internal data class SettingsNavigationState(
    val stack: List<SettingsDestination> = emptyList(),
) {
    val isOpen: Boolean
        get() = stack.isNotEmpty()

    val current: SettingsDestination?
        get() = stack.lastOrNull()

    val rootVisible: Boolean
        get() = SettingsDestination.Root in stack

    val syncPanelVisible: Boolean
        get() = current == SettingsDestination.SyncAndBackup

    val httpServerVisible: Boolean
        get() = current == SettingsDestination.HttpServer

    val s3Visible: Boolean
        get() = current == SettingsDestination.S3

    val conflictsVisible: Boolean
        get() = current == SettingsDestination.Conflicts

    val externalCalendarsVisible: Boolean
        get() = current == SettingsDestination.ExternalCalendars

    fun reduce(action: SettingsNavigationAction): SettingsNavigationState = when (action) {
        is SettingsNavigationAction.OpenHomeItem -> when {
            action.destination !in homeDestinations -> this
            action.fromProfile && !isOpen -> SettingsNavigationState(listOf(SettingsDestination.Profile, action.destination))
            current == SettingsDestination.Root -> copy(stack = stack + action.destination)
            else -> this
        }

        SettingsNavigationAction.OpenSettings ->
            if (isOpen) this else SettingsNavigationState(listOf(SettingsDestination.Root))

        SettingsNavigationAction.CloseSettings ->
            if (isOpen) SettingsNavigationState() else this

        SettingsNavigationAction.OpenAppearance ->
            openChild(SettingsDestination.Appearance)

        SettingsNavigationAction.OpenSyncAndBackup ->
            openChild(SettingsDestination.SyncAndBackup)

        SettingsNavigationAction.OpenHttpServer ->
            openChild(SettingsDestination.HttpServer)

        SettingsNavigationAction.OpenS3 ->
            openChild(SettingsDestination.S3)

        SettingsNavigationAction.OpenConflicts ->
            openChild(SettingsDestination.Conflicts)

        SettingsNavigationAction.OpenExternalCalendars ->
            openChild(SettingsDestination.ExternalCalendars)

        SettingsNavigationAction.Back -> pop()

        SettingsNavigationAction.HttpAuthenticationCompleted ->
            if (httpServerVisible) pop() else this

        SettingsNavigationAction.ConflictQueueCleared ->
            if (conflictsVisible) pop() else this
    }

    private fun pop(): SettingsNavigationState {
        val remaining = stack.dropLast(1)
        return if (remaining == listOf(SettingsDestination.Profile)) SettingsNavigationState() else copy(stack = remaining)
    }

    private fun openChild(destination: SettingsDestination): SettingsNavigationState {
        val canOpen = when (destination) {
            SettingsDestination.Appearance,
            SettingsDestination.RecentlyDeletedOptions,
            SettingsDestination.SyncAndBackup,
            SettingsDestination.ExternalCalendars,
            -> current == SettingsDestination.Root

            SettingsDestination.HttpServer,
            SettingsDestination.S3,
            SettingsDestination.Conflicts,
            -> current == SettingsDestination.SyncAndBackup

            else -> false
        }
        if (!canOpen) return this
        return SettingsNavigationState(stack + destination)
    }
}

internal fun restoredSettingsNavigation(names: List<String>): SettingsNavigationState {
    val restored = names.mapNotNull { name ->
        SettingsDestination.entries.firstOrNull { it.name == name }
    }
    return if (restored in validSettingsPaths) {
        SettingsNavigationState(restored)
    } else if (restored.isNotEmpty() && restored.first() == SettingsDestination.Root) {
        SettingsNavigationState(listOf(SettingsDestination.Root))
    } else {
        SettingsNavigationState()
    }
}

private val homeDestinations = setOf(
    SettingsDestination.Appearance, SettingsDestination.MainTabs, SettingsDestination.CalendarDisplay,
    SettingsDestination.CompletedOptions, SettingsDestination.RecentlyDeletedOptions,
    SettingsDestination.HttpServer, SettingsDestination.SyncAndBackup,
    SettingsDestination.ExternalCalendars, SettingsDestination.About,
)

private val validSettingsPaths = buildSet<List<SettingsDestination>> {
    add(emptyList())
    add(listOf(SettingsDestination.Root))
    for (origin in listOf(SettingsDestination.Root, SettingsDestination.Profile)) {
        homeDestinations.forEach { add(listOf(origin, it)) }
        for (target in listOf(SettingsDestination.HttpServer, SettingsDestination.S3, SettingsDestination.Conflicts)) {
            add(listOf(origin, SettingsDestination.SyncAndBackup, target))
        }
    }
}
