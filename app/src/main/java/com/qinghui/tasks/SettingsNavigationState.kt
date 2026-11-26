package com.qinghui.tasks

internal enum class SettingsDestination {
    Root,
    Appearance,
    SyncAndBackup,
    HttpServer,
    S3,
    Conflicts,
    ExternalCalendars,
}

internal sealed interface SettingsNavigationAction {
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

        SettingsNavigationAction.Back -> when {
            stack.isEmpty() -> this
            stack.size == 1 -> SettingsNavigationState()
            else -> copy(stack = stack.dropLast(1))
        }

        SettingsNavigationAction.HttpAuthenticationCompleted ->
            if (httpServerVisible) copy(stack = stack.dropLast(1)) else this

        SettingsNavigationAction.ConflictQueueCleared ->
            if (conflictsVisible) copy(stack = stack.dropLast(1)) else this
    }

    private fun openChild(destination: SettingsDestination): SettingsNavigationState {
        val canOpen = when (destination) {
            SettingsDestination.Appearance,
            SettingsDestination.SyncAndBackup,
            SettingsDestination.ExternalCalendars,
            -> current == SettingsDestination.Root

            SettingsDestination.HttpServer,
            SettingsDestination.S3,
            SettingsDestination.Conflicts,
            -> current == SettingsDestination.SyncAndBackup

            SettingsDestination.Root -> false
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

private val validSettingsPaths = setOf(
    emptyList(),
    listOf(SettingsDestination.Root),
    listOf(SettingsDestination.Root, SettingsDestination.Appearance),
    listOf(SettingsDestination.Root, SettingsDestination.SyncAndBackup),
    listOf(SettingsDestination.Root, SettingsDestination.SyncAndBackup, SettingsDestination.HttpServer),
    listOf(SettingsDestination.Root, SettingsDestination.SyncAndBackup, SettingsDestination.S3),
    listOf(SettingsDestination.Root, SettingsDestination.SyncAndBackup, SettingsDestination.Conflicts),
    listOf(SettingsDestination.Root, SettingsDestination.ExternalCalendars),
)
