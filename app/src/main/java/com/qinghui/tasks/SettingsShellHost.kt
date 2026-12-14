// Settings navigation host. SettingsNavigationState.stack is the single source of truth: child
// pages, pop behavior and restored paths derive from it, and only valid paths survive process
// death.
// The same QhChildPageMotion is rendered for both the settings root and the profile origin, so
// returning can restore focus to the shortcut that opened the child. Back is suppressed while
// the archive covers settings (coveredByArchive).
// Harmony counterpart: pages/SettingsPlaceholderPage.ets / the settings host in pages/Index.ets.
package com.qinghui.tasks

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.appearance.AppearanceSettingsScreen
import com.qinghui.tasks.appearance.QhAppearanceScene
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.TaskBackup
import com.qinghui.tasks.data.TaskBackupPayload
import com.qinghui.tasks.design.QhAlertDialog as AlertDialog
import com.qinghui.tasks.design.QhChildPageHost
import com.qinghui.tasks.design.QhChildPageMotion
import com.qinghui.tasks.design.QhBackupMergeDialog
import com.qinghui.tasks.design.QhS3Settings
import com.qinghui.tasks.design.QhSyncConflictDialog
import com.qinghui.tasks.design.QhSyncServerSettings
import com.qinghui.tasks.design.QhSyncSettings
import com.qinghui.tasks.interaction.QhInteractionRules
import com.qinghui.tasks.design.QhTextButton as TextButton
import com.qinghui.tasks.sync.HttpSettingsStore
import com.qinghui.tasks.sync.S3SettingsStore
import com.qinghui.tasks.sync.SyncController
import com.qinghui.tasks.sync.SyncEvent
import com.qinghui.tasks.sync.SyncUiState
import kotlinx.coroutines.launch

@Stable
internal class SettingsShellHostState(
    initialNavigation: SettingsNavigationState = SettingsNavigationState(),
) {
    var navigation by mutableStateOf(initialNavigation)
        private set

    val childMotion = QhChildPageMotion(initialNavigation.childPage)

    // The reducer is the only mutation point; no-op actions must not re-open or animate a page.
    fun dispatch(action: SettingsNavigationAction) {
        val next = navigation.reduce(action)
        if (next == navigation) return
        next.childPage?.let(childMotion::open)
        navigation = next
    }
}

// Persist only stack names; invalid or partial paths are dropped on restore.
private val settingsShellHostStateSaver = listSaver<SettingsShellHostState, String>(
    save = { state -> state.navigation.stack.map { it.name } },
    restore = { names -> SettingsShellHostState(restoredSettingsNavigation(names)) },
)

@Composable
internal fun rememberSettingsShellHostState(): SettingsShellHostState =
    rememberSaveable(saver = settingsShellHostStateSaver) { SettingsShellHostState() }

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun SettingsShellHost(
    state: SettingsShellHostState,
    appSettings: AppSettings,
    appPreferences: AppPreferences,
    syncController: SyncController,
    syncUi: SyncUiState,
    s3Settings: S3SettingsStore,
    httpSettings: HttpSettingsStore,
    conflictTasks: List<Task>,
    projects: List<TaskProject>,
    categories: List<TaskCategory>,
    kanbanStatuses: List<TaskKanbanStatus>,
    externalCalendarController: ExternalCalendarController,
    coveredByArchive: Boolean,
    onOpenCompletedTasks: () -> Unit,
    onRefreshConflicts: suspend () -> Boolean,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var pendingBackup by remember { mutableStateOf<TaskBackupPayload?>(null) }
    val navigation = state.navigation

    val exportBackupLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.CreateDocument(TaskBackup.MIME_TYPE),
    ) { uri ->
        uri?.let(syncController::exportBackup)
    }
    val importBackupLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.OpenDocument(),
    ) { uri ->
        uri?.let(syncController::importBackup)
    }

    LaunchedEffect(syncController) {
        syncController.events.collect { event ->
            if (event is SyncEvent.BackupDecoded) pendingBackup = event.payload
        }
    }

    pendingBackup?.let { backup ->
        QhBackupMergeDialog(
            backup = backup,
            onDismiss = { pendingBackup = null },
            onConfirm = {
                pendingBackup = null
                syncController.mergeBackup(backup)
            },
        )
    }

    if (navigation.syncPanelVisible) {
        QhSyncSettings(
            httpConfigured = httpSettings.isConfigured(),
            httpAutoSync = httpSettings.autoSyncEnabled(),
            s3Configured = s3Settings.isConfigured(),
            lastSyncAt = syncUi.lastSyncAt,
            syncStatus = syncUi.syncStatus,
            syncing = syncUi.syncing,
            syncingMessage = syncUi.syncingMessage,
            conflictCount = conflictTasks.size,
            onDismiss = { state.dispatch(SettingsNavigationAction.Back) },
            onOpenHttp = { state.dispatch(SettingsNavigationAction.OpenHttpServer) },
            onOpenS3 = { state.dispatch(SettingsNavigationAction.OpenS3) },
            onOpenConflicts = {
                scope.launch {
                    try {
                        if (onRefreshConflicts() && state.navigation === navigation) {
                            state.dispatch(SettingsNavigationAction.OpenConflicts)
                        }
                    } catch (_: android.database.sqlite.SQLiteException) {
                        if (state.navigation === navigation) {
                            android.widget.Toast.makeText(context, "任务列表刷新失败，请重试。", android.widget.Toast.LENGTH_SHORT).show()
                        }
                    }
                }
            },
            onHttpAutoSyncChanged = syncController::setHttpAutoSync,
            onSync = { syncController.requestSync(manual = true) },
            onExportBackup = {
                val filename = syncController.suggestedBackupFileName()
                runCatching { exportBackupLauncher.launch(filename) }
                    .onFailure { error ->
                        syncController.reportBackupPickerFailure(
                            export = true,
                            error = error as? Exception ?: Exception(error),
                        )
                    }
            },
            onImportBackup = {
                runCatching {
                    importBackupLauncher.launch(
                        arrayOf(TaskBackup.MIME_TYPE, "text/plain", "*/*"),
                    )
                }.onFailure { error ->
                    syncController.reportBackupPickerFailure(
                        export = false,
                        error = error as? Exception ?: Exception(error),
                    )
                }
            },
        )
    }

    if (navigation.httpServerVisible) {
        QhSyncServerSettings(
            initialUrl = httpSettings.baseUrl(),
            accountEmail = syncUi.accountEmail,
            accountDisplayName = syncUi.accountDisplayName,
            workspaceName = syncUi.workspaceName,
            loggedIn = httpSettings.isConfigured(),
            initialAutoSync = httpSettings.autoSyncEnabled(),
            syncStatus = syncUi.syncStatus,
            syncing = syncUi.syncing,
            syncingMessage = syncUi.syncingMessage,
            firstLoginMergePrompt = syncUi.firstLoginMergePrompt,
            offlineAccountAction = syncUi.offlineAccountAction,
            onResolveFirstLoginMerge = syncController::resolveFirstLoginMerge,
            onCancelFirstLoginMerge = syncController::cancelFirstLoginMerge,
            onConfirmOfflineAccountAction = syncController::confirmOfflineAccountAction,
            onCancelOfflineAccountAction = syncController::cancelOfflineAccountAction,
            onDismiss = { state.dispatch(SettingsNavigationAction.Back) },
            onAuthenticate = syncController::authenticateHttp,
            onLogout = syncController::logoutHttpAccount,
        )
    }

    if (navigation.s3Visible) {
        QhS3Settings(
            initialEndpoint = s3Settings.endpoint(),
            initialBucket = s3Settings.bucket(),
            initialObjectKey = s3Settings.objectKey(),
            initialRegion = s3Settings.region(),
            initialAccessKeyId = s3Settings.accessKeyId(),
            secretAlreadySaved = s3Settings.hasSecret(),
            initialAutoSync = s3Settings.autoSyncEnabled(),
            syncing = syncUi.syncing,
            syncingMessage = syncUi.syncingMessage,
            syncStatus = syncUi.syncStatus,
            onDismiss = { state.dispatch(SettingsNavigationAction.Back) },
            onSave = syncController::saveS3,
            onTestConnection = syncController::requestS3ConnectionTest,
            onAutoSyncChanged = syncController::setS3AutoSync,
            onSync = {
                state.dispatch(SettingsNavigationAction.Back)
                syncController.requestSync(manual = true)
            },
            onClear = syncController::clearS3,
        )
    }

    if (navigation.conflictsVisible) {
        QhSyncConflictDialog(
            tasks = conflictTasks,
            projects = projects,
            categories = categories,
            kanbanStatuses = kanbanStatuses,
            onDismiss = { state.dispatch(SettingsNavigationAction.Back) },
            onResolve = syncController::resolveConflict,
        )
    }

    val motion = state.childMotion
    // "我的" and drawer "设置" differ only in origin; the same motion keeps back/return focus
    // consistent.
    val profileOrigin = navigation.stack.firstOrNull() == SettingsDestination.Profile ||
        motion.displayed?.parent == SettingsDestination.Profile
    val goBack = {
        if (state.navigation.childPage != null) state.dispatch(SettingsNavigationAction.Back)
    }
    val settingsHome: @Composable () -> Unit = {
        QhAppearanceScene("settings") {
            SettingsHome(
                profile = false, sync = syncUi,
                modifier = Modifier.hidePlanningPageBackground(navigation.current != SettingsDestination.Root),
                restoreShortcut = motion.returnedFrom?.takeIf { it.parent == SettingsDestination.Root }?.child,
                onFocusRestored = motion::focusRestored,
                onNavigate = { state.dispatch(SettingsNavigationAction.CloseSettings) },
                onOpen = { state.dispatch(SettingsNavigationAction.OpenHomeItem(it)) },
            )
        }
    }
    val settingsChild: @Composable (SettingsChildPage) -> Unit = { page ->
        when (val detail = page.child) {
            SettingsDestination.MainTabs, SettingsDestination.CalendarDisplay,
            SettingsDestination.CompletedOptions, SettingsDestination.RecentlyDeletedOptions -> QhAppearanceScene("settings") {
                SettingsOptionsScreen(
                    destination = detail, settings = appSettings,
                    onBack = goBack,
                    onMainTabsChanged = { scope.launch { appPreferences.setMainTabs(it) } },
                    onCompletedModeChanged = { scope.launch { appPreferences.setCompletedTasksMode(it) } },
                    onTrashRetentionChanged = { scope.launch { appPreferences.setTrashRetentionDays(it) } },
                    onCalendarMaxTasksChanged = { scope.launch { appPreferences.setCalendarMaxTasksPerDay(it) } },
                    onCalendarTitleCharsChanged = { scope.launch { appPreferences.setCalendarTitleChars(it) } },
                    onCalendarShowLunarChanged = { scope.launch { appPreferences.setCalendarShowLunar(it) } },
                    onCalendarShowHolidaysChanged = { scope.launch { appPreferences.setCalendarShowHolidays(it) } },
                    onCalendarShowObservancesChanged = { scope.launch { appPreferences.setCalendarShowObservances(it) } },
                    onOpenCompletedTasks = onOpenCompletedTasks,
                )
            }
            SettingsDestination.Appearance -> QhAppearanceScene("appearance") {
                AppearanceSettingsScreen(
                    settings = appSettings,
                    onBack = goBack,
                    applyAppearance = appPreferences::applyAppearance,
                    saveDisplay = { change, onFailure ->
                        scope.launch(start = kotlinx.coroutines.CoroutineStart.UNDISPATCHED) {
                            try {
                                appPreferences.updateDisplay(change)
                            } catch (_: java.io.IOException) {
                                onFailure()
                            }
                        }
                    },
                )
            }
            SettingsDestination.ExternalCalendars -> ExternalCalendarPageHost(
                controller = externalCalendarController,
                serverConfigured = httpSettings.isConfigured(),
                onBack = goBack,
            )
            else -> error("Unexpected full-screen settings child: $detail")
        }
    }

    // Keep the settings composition mounted while open; the archive may cover it and returning
    // should restore scroll/focus.
    PageTransition(
        visible = navigation.rootVisible && navigation.isOpen,
        onBack = if (navigation.current == SettingsDestination.Root && !coveredByArchive) {
            { state.dispatch(SettingsNavigationAction.CloseSettings) }
        } else {
            null
        },
        // The root settings page has no parent transition to drive; a plain back
        // callback closes it reliably with both key and predictive back.
        predictiveBack = false,
    ) {
        QhChildPageHost(
            motion,
            navigation.childPage,
            handleBack = !coveredByArchive,
            onBack = goBack,
            backgroundColor = Canvas,
            parent = settingsHome,
        ) { page -> settingsChild(page) }
    }
    if (profileOrigin) {
        QhChildPageHost(
            motion,
            navigation.childPage,
            handleBack = !coveredByArchive,
            onBack = goBack,
            modifier = Modifier.qhShellPageLayer(motion),
            backgroundColor = Canvas,
        ) { page -> settingsChild(page) }
    }

    ExternalCalendarEventHost(externalCalendarController)

    if (navigation.current == SettingsDestination.About) {
        AlertDialog(
            onDismissRequest = { state.dispatch(SettingsNavigationAction.Back) },
            title = {
                Text(
                    QhInteractionRules.settingsHomeLabel("about"),
                    fontWeight = FontWeight.Bold,
                )
            },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text(
                        "版本 ${appVersionLabel(context)}",
                        color = Ink,
                        style = MaterialTheme.typography.titleSmall,
                    )
                    Text(
                        "本地优先的多用户任务与日程应用。任务默认保存在本机 SQLite，可在设置中登录自己的清辉服务器，或配置 S3 兼容存储备份。",
                        color = Muted,
                        style = MaterialTheme.typography.bodyMedium,
                    )
                    Text(
                        "数据与凭据不会写入源码或调试日志；服务器 Token 和对象存储密钥使用 Android Keystore 加密保存。",
                        color = Muted,
                        style = MaterialTheme.typography.bodyMedium,
                    )
                }
            },
            confirmButton = {
                TextButton(onClick = { state.dispatch(SettingsNavigationAction.Back) }) {
                    Text("知道了")
                }
            },
        )
    }

}
