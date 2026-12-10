// Orchestrates every sync/backup/account action for the UI: foreground and queued HTTP/S3 sync,
// external calendar refresh, backup import/export, conflict resolution and account switching.
// Only one sync runs at a time via SyncCoordinator (shared with the background worker), and HTTP
// takes precedence over S3 whenever a server is configured. Sync runs on Main.immediate while the
// clients move their own IO to Dispatchers.IO.
// Harmony counterpart: harmony/entry/src/main/ets/data/SyncEngine.ets (same protocol and UX states).
package com.qinghui.tasks.sync

import android.content.Context
import android.net.Uri
import com.qinghui.tasks.TaskFilterStore
import com.qinghui.tasks.data.ExternalCalendarStore
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskBackup
import com.qinghui.tasks.data.TaskBackupPayload
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.TaskRepository
import com.qinghui.tasks.interaction.QhControlPolicy
import com.qinghui.tasks.data.TaskWorkspace
import com.qinghui.tasks.data.OrganizerRepository
import com.qinghui.tasks.data.markDeleted
import com.qinghui.tasks.data.mergeSavedFilters
import com.qinghui.tasks.interaction.QhInteractionRules
import com.qinghui.tasks.notifications.NotificationScheduler
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.Job
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import java.io.IOException
import java.time.LocalDateTime
import java.util.concurrent.atomic.AtomicLong

internal sealed interface SyncEvent {
    data object DataChanged : SyncEvent
    data class Message(val text: String, val long: Boolean) : SyncEvent
    data object TaskPullNeedsAccount : SyncEvent
    data class TaskPullFailed(val text: String) : SyncEvent
    data class BackupDecoded(val payload: TaskBackupPayload) : SyncEvent
    data class ReminderAccessRequested(val task: Task) : SyncEvent
    data object HttpAuthenticationCompleted : SyncEvent
    data object ConflictQueueCleared : SyncEvent
}

internal class SyncController(
    context: Context,
    private val repository: TaskRepository,
    private val s3Settings: S3SettingsStore,
    private val httpSettings: HttpSettingsStore,
    private val categoryStore: TaskCategoryStore,
    private val projectStore: TaskProjectStore,
    private val projectFolderStore: ProjectFolderStore,
    private val taskFilterStore: TaskFilterStore,
    private val kanbanStatusStore: TaskKanbanStatusStore,
) {
    private val appContext = context.applicationContext
    private val httpAuth = HttpAuthClient(appContext)
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val mutableEvents = MutableSharedFlow<SyncEvent>(extraBufferCapacity = 16)
    private val mutableState = MutableStateFlow(loadInitialState())
    private val reminderReconcileMutex = Mutex()
    private val reminderReconcileGeneration = AtomicLong(0)
    private var syncQueued = false
    private var syncQueuedManual = false
    private var syncQueuedPull = false
    private var pendingFirstLogin: PendingFirstLogin? = null
    private var pendingOfflineSwitch: PendingOfflineSwitch? = null

    val events: SharedFlow<SyncEvent> = mutableEvents.asSharedFlow()
    val state: StateFlow<SyncUiState> = mutableState.asStateFlow()

    private data class PendingFirstLogin(
        val session: HttpAuthSession,
        val url: String,
        val autoSync: Boolean,
    )

    private data class PendingOfflineSwitch(
        val session: HttpAuthSession,
        val url: String,
        val autoSync: Boolean,
        val register: Boolean,
    )

    private var lastAutoSyncAt: Long = 0L
    private var autoSyncDelay: Job? = null

    private fun scheduleAutoSyncAfter(delayMillis: Long) {
        autoSyncDelay?.cancel()
        autoSyncDelay = scope.launch {
            delay(delayMillis)
            autoSyncDelay = null
            requestSync(manual = false)
        }
    }

    fun requestSync(manual: Boolean, pull: Boolean = false, force: Boolean = false) {
        if (mutableState.value.syncing) {
            syncQueued = true
            syncQueuedManual = syncQueuedManual || manual
            syncQueuedPull = syncQueuedPull || pull
            if (pull) mutableState.update { it.copy(manualSyncing = true) }
            return
        }
        if (!manual && !force) {
            // Foreground auto-sync is throttled so screen changes cannot spam the server; manual
            // requests always run.
            val now = System.currentTimeMillis()
            val remaining = QhControlPolicy.syncForegroundThrottleSeconds * 1000L -
                (now - lastAutoSyncAt)
            if (remaining > 0) {
                scheduleAutoSyncAfter(remaining)
                return
            }
        }
        if (httpSettings.hasBoundAccount() && !httpSettings.isConfigured()) {
            // A bound account without a token means the session was cleared (for example after a
            // 401); ask the user to sign in again instead of silently falling back to S3.
            if (pull) {
                mutableEvents.tryEmit(SyncEvent.TaskPullNeedsAccount)
            } else if (manual) {
                mutableEvents.tryEmit(SyncEvent.Message("请重新登录清辉服务器，同步待上传的编辑", long = true))
            }
            return
        }
        val configuration = currentConfiguration()
        when (configuration.decideSyncRequest(manual)) {
            SyncRequestDecision.Ignore -> return
            SyncRequestDecision.ShowConfigurationHint -> {
                if (pull) {
                    mutableEvents.tryEmit(SyncEvent.TaskPullNeedsAccount)
                } else {
                    mutableEvents.tryEmit(
                        SyncEvent.Message("请先配置清辉服务器同步", long = true),
                    )
                }
                return
            }
            SyncRequestDecision.Run -> Unit
        }
        if (!manual) lastAutoSyncAt = System.currentTimeMillis()
        autoSyncDelay?.cancel()
        autoSyncDelay = null

        val httpConfigured = configuration.httpConfigured
        val s3Configured = configuration.s3Configured
        mutableState.update {
            it.copy(syncing = true, manualSyncing = pull, syncingMessage = "正在同步任务…")
        }
        scope.launch {
            var report = SyncStatusReport()
            try {
                SyncCoordinator.withLock {
                    // HTTP wins when configured; S3 is the local-first fallback only while no
                    // server account is active.
                    if (httpConfigured) {
                        updateSyncingMessage("正在同步清辉服务器…")
                        try {
                            val result = HttpSyncClient(appContext).sync()
                            report = report.addSummary(
                                httpSyncSummary(
                                    pulled = result.pulled,
                                    pushed = result.pushed,
                                    duplicates = result.duplicates,
                                    conflicts = result.conflicts,
                                ),
                            )
                        } catch (error: Exception) {
                            report = report.addFailure(
                                "服务器：${error.message ?: "请检查网络和设置"}",
                            )
                        }
                        if (!pull) {
                            try {
                                val result = ExternalCalendarSyncClient(appContext).syncAll()
                                report = report.addSummary(
                                    externalCalendarSyncSummary(result.subscriptions, result.events),
                                )
                            } catch (error: Exception) {
                                report = report.addFailure(
                                    "外部日历：${error.message ?: "同步失败"}",
                                )
                            }
                        }
                    } else if (s3Configured) {
                        updateSyncingMessage("正在同步 S3 备份…")
                        try {
                            val result = S3SyncClient(appContext).sync()
                            report = report.addSummary(
                                s3SyncSummary(result.pulled, result.pushed),
                            )
                        } catch (error: Exception) {
                            report = report.addFailure(
                                "S3：${error.message ?: "请检查网络和设置"}",
                            )
                        }
                    }

                    mutableEvents.emit(SyncEvent.DataChanged)

                    val syncedAt = System.currentTimeMillis()
                    val status = report.status()
                    mutableState.update {
                        it.copy(syncStatus = status, lastSyncAt = syncedAt)
                    }
                    if (httpConfigured) {
                        httpSettings.recordSyncStatus(status, syncedAt)
                    } else {
                        s3Settings.recordSyncCompleted(syncedAt)
                        s3Settings.recordSyncStatus(status)
                    }
                    reconcileRemindersInBackground()
                    if (pull && report.failures.isNotEmpty()) {
                        mutableEvents.emit(SyncEvent.TaskPullFailed(status))
                    } else if (manual && !pull) {
                        mutableEvents.emit(SyncEvent.Message(status, long = true))
                    }
                }
            } catch (error: Exception) {
                val status = syncFailureMessage(error)
                mutableState.update { it.copy(syncStatus = status) }
                if (httpConfigured) {
                    httpSettings.recordSyncStatus(status)
                } else {
                    s3Settings.recordSyncStatus(status)
                }
                if (pull) {
                    mutableEvents.emit(SyncEvent.TaskPullFailed(status))
                } else if (manual) {
                    mutableEvents.emit(SyncEvent.Message(status, long = true))
                }
            } finally {
                val queued = syncQueued
                val queuedManual = syncQueuedManual
                val queuedPull = syncQueuedPull
                mutableState.update {
                    it.copy(syncing = false, manualSyncing = queued && queuedPull)
                }
                clearInvalidatedSessionIfNeeded()
                reloadStoredAccount()
                if (queued) {
                    syncQueued = false
                    syncQueuedManual = false
                    syncQueuedPull = false
                    requestSync(queuedManual, queuedPull, force = true)
                }
            }
        }
    }

    private fun reconcileRemindersInBackground() {
        // Generation + mutex let a newer sync cancel an older reminder pass instead of letting
        // stale task rows reschedule or cancel alarms.
        val generation = reminderReconcileGeneration.incrementAndGet()
        scope.launch(Dispatchers.IO) {
            reminderReconcileMutex.withLock {
                if (generation != reminderReconcileGeneration.get()) return@withLock
                val rows = repository.all(includeDeleted = true)
                for (task in rows) {
                    if (generation != reminderReconcileGeneration.get()) return@withLock
                    if (task.deleted) {
                        runCatching { NotificationScheduler.cancel(appContext, task.id) }
                    } else {
                        runCatching { NotificationScheduler.schedule(appContext, task) }
                    }
                }
            }
        }
    }

    fun requestS3ConnectionTest() {
        if (mutableState.value.syncing) return
        mutableState.update {
            it.copy(syncing = true, syncingMessage = "正在测试 S3 连接…")
        }
        scope.launch {
            try {
                val status = try {
                    S3SyncClient(appContext).testConnection()
                } catch (error: Exception) {
                    s3ConnectionFailure(error)
                }
                mutableState.update { it.copy(syncStatus = status) }
                s3Settings.recordSyncStatus(status)
            } finally {
                mutableState.update {
                    it.copy(syncing = false, syncingMessage = "正在同步任务…")
                }
            }
        }
    }

    fun authenticateHttp(
        url: String,
        register: Boolean,
        displayName: String,
        email: String,
        password: String,
        autoSync: Boolean,
    ) {
        if (mutableState.value.syncing || pendingFirstLogin != null || pendingOfflineSwitch != null) return
        mutableState.update {
            it.copy(
                syncing = true,
                syncingMessage = when {
                    register -> "正在创建账号…"
                    httpSettings.accountEmail().isNotBlank() -> QhInteractionRules.accountSwitchProgress
                    else -> "正在登录…"
                },
                offlineAccountAction = null,
            )
        }
        var authenticated = false
        scope.launch {
            try {
                SyncCoordinator.withLock {
                    var preSyncError: Exception? = null
                    var preSyncConflicts = 0
                    var preSyncHasUnsyncedData = false
                    if (httpSettings.isConfigured()) {
                        try {
                            // Sync the old account before switching so pending edits are not lost;
                            // conflicts or failures gate the switch behind explicit confirmation.
                            preSyncConflicts = HttpSyncClient(appContext).sync().conflicts
                            preSyncHasUnsyncedData = hasUnsyncedAccountData()
                        } catch (error: Exception) {
                            httpSettings.consumeSessionInvalidation()
                            preSyncError = error
                        }
                    } else if (httpSettings.hasBoundAccount()) {
                        preSyncError = IOException("旧账号会话已失效")
                    }

                    val session = if (register) {
                        httpAuth.register(url, displayName, email, password)
                    } else {
                        httpAuth.login(url, email, password)
                    }
                    val previousEmail = httpSettings.accountEmail()
                    val previousWorkspace = httpSettings.workspaceId()
                    val previousUrl = httpSettings.baseUrl()
                    val changesAccount = QhInteractionRules.accountIdentityChanges(
                        previousEmail,
                        previousUrl,
                        session.email,
                        url,
                    ) || (previousEmail.isNotBlank() && previousWorkspace != session.workspaceId)
                    val requiresRiskConfirmation = QhInteractionRules.accountSyncRequiresRiskConfirmation(
                        syncFailed = preSyncError != null,
                        conflicts = preSyncConflicts,
                        hasUnsyncedData = preSyncHasUnsyncedData,
                    )
                    if (changesAccount && requiresRiskConfirmation) {
                        pendingOfflineSwitch = PendingOfflineSwitch(
                            session = session,
                            url = url,
                            autoSync = autoSync,
                            register = register,
                        )
                        val status = offlineAccountSyncFailure(
                            OfflineAccountAction.Switch,
                            offlineAccountDetail(
                                preSyncError,
                                preSyncConflicts,
                                preSyncHasUnsyncedData,
                            ),
                        )
                        mutableState.update {
                            it.copy(
                                syncStatus = status,
                                offlineAccountAction = OfflineAccountAction.Switch,
                            )
                        }
                        mutableEvents.emit(SyncEvent.Message(status, long = true))
                    } else {
                        val oldConfig = httpSettings.config().takeIf { changesAccount }
                        if (changesAccount) {
                            clearLocalAccountData(requireSynced = true)
                        }
                        val localTaskCount = repository.all().size
                        // A first login with local tasks asks whether to merge or replace them, so
                        // the server workspace is never chosen implicitly.
                        if (requiresFirstLoginMerge(previousEmail, register, localTaskCount)) {
                            pendingFirstLogin = PendingFirstLogin(session, url, autoSync)
                            mutableState.update {
                                it.copy(
                                    firstLoginMergePrompt = FirstLoginMergePrompt(
                                        email = session.email,
                                        localTaskCount = localTaskCount,
                                    ),
                                    syncStatus = "请选择本机任务的处理方式",
                                )
                            }
                        } else {
                            applyAuthenticatedSession(session, url, autoSync, register)
                            authenticated = true
                        }
                        if (authenticated) {
                            // Best-effort server-side logout of the previous session; local state
                            // has already switched, so a failure here is not user-facing.
                            oldConfig?.let { config ->
                                scope.launch { runCatching { httpAuth.logout(config) } }
                            }
                        }
                    }
                }
            } catch (error: Exception) {
                val status = authenticationFailureStatus(register, error)
                mutableState.update { it.copy(syncStatus = status) }
                if (httpSettings.isConfigured()) {
                    httpSettings.recordSyncStatus(status)
                }
            } finally {
                mutableState.update {
                    it.copy(syncing = false, syncingMessage = "正在同步任务…")
                }
            }
            if (authenticated) {
                mutableEvents.emit(SyncEvent.HttpAuthenticationCompleted)
                mutableEvents.emit(
                    SyncEvent.Message(mutableState.value.syncStatus, long = false),
                )
                requestSync(manual = true)
            }
        }
    }

    fun resolveFirstLoginMerge(mergeLocal: Boolean) {
        val pending = pendingFirstLogin ?: return
        if (mutableState.value.syncing) return
        mutableState.update {
            it.copy(
                syncing = true,
                syncingMessage = if (mergeLocal) "正在合并本机任务…" else "正在使用账号云端数据…",
            )
        }
        scope.launch {
            var authenticated = false
            try {
                SyncCoordinator.withLock {
                    httpSettings.saveSession(
                        baseUrl = pending.url,
                        token = pending.session.token,
                        email = pending.session.email,
                        displayName = pending.session.displayName,
                        workspaceId = pending.session.workspaceId,
                        workspaceName = pending.session.workspaceName,
                        expiresAt = pending.session.expiresAt,
                    )
                    if (!mergeLocal) clearLocalAccountData(requireSynced = false)
                    httpSettings.setAutoSyncEnabled(pending.autoSync)
                    val status = authenticationSuccessStatus(false, pending.session.email)
                    mutableState.update {
                        it.copy(
                            accountEmail = pending.session.email,
                            accountDisplayName = pending.session.displayName,
                            workspaceName = pending.session.workspaceName,
                            syncStatus = status,
                            firstLoginMergePrompt = null,
                        )
                    }
                    httpSettings.recordSyncStatus(status)
                    SyncWorkScheduler.refresh(appContext)
                    pendingFirstLogin = null
                    authenticated = true
                }
            } catch (error: Exception) {
                val status = authenticationFailureStatus(false, error)
                mutableState.update { it.copy(syncStatus = status) }
                mutableEvents.emit(SyncEvent.Message(status, long = true))
            } finally {
                mutableState.update {
                    it.copy(syncing = false, syncingMessage = "正在同步任务…")
                }
            }
            if (authenticated) {
                mutableEvents.emit(SyncEvent.HttpAuthenticationCompleted)
                mutableEvents.emit(
                    SyncEvent.Message(mutableState.value.syncStatus, long = false),
                )
                requestSync(manual = true)
            }
        }
    }

    fun cancelFirstLoginMerge() {
        if (mutableState.value.syncing) return
        val pending = pendingFirstLogin ?: return
        pendingFirstLogin = null
        mutableState.update {
            it.copy(
                firstLoginMergePrompt = null,
                syncStatus = "已取消登录，本机任务未改变",
            )
        }
        scope.launch {
            runCatching {
                httpAuth.logout(
                    HttpConnectionConfig(
                        baseUrl = pending.url.trim().trimEnd('/'),
                        token = pending.session.token,
                        deviceId = httpSettings.deviceId(),
                    ),
                )
            }
        }
    }

    private suspend fun applyAuthenticatedSession(
        session: HttpAuthSession,
        url: String,
        autoSync: Boolean,
        register: Boolean,
    ) {
        httpSettings.saveSession(
            baseUrl = url,
            token = session.token,
            email = session.email,
            displayName = session.displayName,
            workspaceId = session.workspaceId,
            workspaceName = session.workspaceName,
            expiresAt = session.expiresAt,
        )
        httpSettings.setAutoSyncEnabled(autoSync)
        val status = authenticationSuccessStatus(register, session.email)
        mutableState.update {
            it.copy(
                accountEmail = session.email,
                accountDisplayName = session.displayName,
                workspaceName = session.workspaceName,
                syncStatus = status,
                firstLoginMergePrompt = null,
            )
        }
        httpSettings.recordSyncStatus(status)
        SyncWorkScheduler.refresh(appContext)
    }

    fun logoutHttpAccount() {
        if (mutableState.value.syncing || pendingOfflineSwitch != null) return
        val config = httpSettings.config()
        mutableState.update {
            it.copy(
                syncing = true,
                syncingMessage = QhInteractionRules.accountLogoutProgress,
                offlineAccountAction = null,
            )
        }
        scope.launch {
            var syncError: Exception? = null
            var syncConflicts = 0
            var syncHasUnsyncedData = false
            var loggedOut = false
            try {
                SyncCoordinator.withLock {
                    if (config != null && httpSettings.isConfigured()) {
                        try {
                            // Logout first syncs so unsynced edits are uploaded; if that fails, the
                            // action requires explicit confirmation before deleting local data.
                            syncConflicts = HttpSyncClient(appContext).sync().conflicts
                            syncHasUnsyncedData = hasUnsyncedAccountData()
                        } catch (error: Exception) {
                            httpSettings.consumeSessionInvalidation()
                            syncError = error
                        }
                    } else if (httpSettings.hasBoundAccount()) {
                        syncError = IOException("旧账号会话已失效")
                    }
                    val requiresRiskConfirmation = QhInteractionRules.accountSyncRequiresRiskConfirmation(
                        syncFailed = syncError != null,
                        conflicts = syncConflicts,
                        hasUnsyncedData = syncHasUnsyncedData,
                    )
                    if (!requiresRiskConfirmation) {
                        clearLocalAccountData(requireSynced = true)
                        httpSettings.unbindAccount()
                        SyncWorkScheduler.refresh(appContext)
                        loggedOut = true
                    }
                }
                if (loggedOut) {
                    mutableState.update {
                        it.copy(
                            accountEmail = "",
                            accountDisplayName = "",
                            workspaceName = "",
                            syncStatus = QhInteractionRules.accountLogoutSuccess,
                        )
                    }
                    mutableEvents.emit(SyncEvent.DataChanged)
                    config?.let { oldConfig ->
                        scope.launch { runCatching { httpAuth.logout(oldConfig) } }
                    }
                } else {
                    val status = offlineAccountSyncFailure(
                        OfflineAccountAction.Logout,
                        offlineAccountDetail(syncError, syncConflicts, syncHasUnsyncedData),
                    )
                    mutableState.update {
                        it.copy(
                            syncStatus = status,
                            offlineAccountAction = OfflineAccountAction.Logout,
                        )
                    }
                    mutableEvents.emit(SyncEvent.Message(status, long = true))
                }
            } catch (error: Exception) {
                val status = logoutFailureStatus(error)
                mutableState.update { it.copy(syncStatus = status) }
                mutableEvents.emit(SyncEvent.Message(status, long = true))
            } finally {
                mutableState.update {
                    it.copy(syncing = false, syncingMessage = "正在同步任务…")
                }
            }
        }
    }

    fun confirmOfflineAccountAction() {
        when (mutableState.value.offlineAccountAction) {
            OfflineAccountAction.Logout -> forceLogoutHttpAccount()
            OfflineAccountAction.Switch -> confirmOfflineAccountSwitch()
            null -> Unit
        }
    }

    fun cancelOfflineAccountAction() {
        when (mutableState.value.offlineAccountAction) {
            OfflineAccountAction.Logout -> mutableState.update {
                it.copy(
                    offlineAccountAction = null,
                    syncStatus = QhInteractionRules.accountOfflineLogoutCancelled,
                )
            }
            OfflineAccountAction.Switch -> cancelOfflineAccountSwitch()
            null -> Unit
        }
    }

    private fun forceLogoutHttpAccount() {
        if (mutableState.value.syncing) return
        val oldConfig = httpSettings.config()
        mutableState.update {
            it.copy(
                syncing = true,
                syncingMessage = QhInteractionRules.accountForcedLogoutProgress,
                offlineAccountAction = null,
            )
        }
        scope.launch {
            try {
                SyncCoordinator.withLock {
                    clearLocalAccountData(requireSynced = false)
                    httpSettings.unbindAccount()
                    SyncWorkScheduler.refresh(appContext)
                }
                mutableState.update {
                    it.copy(
                        accountEmail = "",
                        accountDisplayName = "",
                        workspaceName = "",
                        syncStatus = QhInteractionRules.accountForcedLogoutSuccess,
                    )
                }
                mutableEvents.emit(SyncEvent.DataChanged)
                oldConfig?.let { config ->
                    scope.launch { runCatching { httpAuth.logout(config) } }
                }
            } catch (error: Exception) {
                val status = logoutFailureStatus(error)
                mutableState.update {
                    it.copy(
                        syncStatus = status,
                        offlineAccountAction = OfflineAccountAction.Logout,
                    )
                }
                mutableEvents.emit(SyncEvent.Message(status, long = true))
            } finally {
                mutableState.update {
                    it.copy(syncing = false, syncingMessage = "正在同步任务…")
                }
            }
        }
    }

    private fun confirmOfflineAccountSwitch() {
        val pending = pendingOfflineSwitch ?: return
        if (mutableState.value.syncing) return
        val oldConfig = httpSettings.config()
        mutableState.update {
            it.copy(
                syncing = true,
                syncingMessage = QhInteractionRules.accountForcedSwitchProgress,
                offlineAccountAction = null,
            )
        }
        scope.launch {
            var authenticated = false
            try {
                SyncCoordinator.withLock {
                    clearLocalAccountData(requireSynced = false)
                    applyAuthenticatedSession(
                        session = pending.session,
                        url = pending.url,
                        autoSync = pending.autoSync,
                        register = pending.register,
                    )
                    pendingOfflineSwitch = null
                    authenticated = true
                }
            } catch (error: Exception) {
                val status = authenticationFailureStatus(pending.register, error)
                mutableState.update {
                    it.copy(
                        syncStatus = status,
                        offlineAccountAction = OfflineAccountAction.Switch,
                    )
                }
                mutableEvents.emit(SyncEvent.Message(status, long = true))
            } finally {
                mutableState.update {
                    it.copy(syncing = false, syncingMessage = "正在同步任务…")
                }
            }
            if (authenticated) {
                oldConfig?.let { config ->
                    scope.launch { runCatching { httpAuth.logout(config) } }
                }
                mutableEvents.emit(SyncEvent.HttpAuthenticationCompleted)
                mutableEvents.emit(SyncEvent.Message(mutableState.value.syncStatus, long = false))
                requestSync(manual = true)
            }
        }
    }

    private fun cancelOfflineAccountSwitch() {
        val pending = pendingOfflineSwitch ?: return
        pendingOfflineSwitch = null
        mutableState.update {
            it.copy(
                offlineAccountAction = null,
                syncStatus = QhInteractionRules.accountOfflineSwitchCancelled,
            )
        }
        scope.launch {
            runCatching {
                httpAuth.logout(
                    HttpConnectionConfig(
                        baseUrl = pending.url.trim().trimEnd('/'),
                        token = pending.session.token,
                        deviceId = httpSettings.deviceId(),
                    ),
                )
            }
        }
    }

    fun setS3AutoSync(enabled: Boolean) {
        s3Settings.setAutoSyncEnabled(enabled)
        SyncWorkScheduler.refresh(appContext)
        if (enabled) requestSync(manual = false)
    }

    fun setHttpAutoSync(enabled: Boolean) {
        httpSettings.setAutoSyncEnabled(enabled)
        SyncWorkScheduler.refresh(appContext)
        if (enabled) requestSync(manual = false)
    }

    fun saveS3(
        endpoint: String,
        bucket: String,
        objectKey: String,
        region: String,
        accessKeyId: String,
        secret: String,
    ): Boolean = runCatching {
        s3Settings.save(endpoint, bucket, objectKey, region, accessKeyId, secret)
    }.onSuccess {
        SyncWorkScheduler.refresh(appContext)
        mutableEvents.tryEmit(
            SyncEvent.Message("S3 连接信息已保存", long = false),
        )
    }.onFailure { error ->
        mutableEvents.tryEmit(
            SyncEvent.Message(error.message ?: "S3 设置无效", long = true),
        )
    }.isSuccess

    fun clearS3() {
        s3Settings.clear()
        SyncWorkScheduler.refresh(appContext)
        mutableEvents.tryEmit(
            SyncEvent.Message("S3 连接信息已清除", long = false),
        )
    }

    fun exportBackup(uri: Uri) {
        scope.launch {
            runCatching {
                withContext(Dispatchers.IO) {
                    val bytes = TaskBackup.encode(
                        repository.all(includeDeleted = true),
                        categoryStore.all(),
                        projectStore.all(),
                        kanbanStatusStore.all(),
                        projectFolderStore.all(),
                        taskFilterStore.all(includeDeleted = true),
                        OrganizerRepository(appContext).backupEntries(),
                    )
                    val output = appContext.contentResolver.openOutputStream(uri, "w")
                        ?: error("无法写入所选文件")
                    output.use { it.write(bytes) }
                    bytes.size
                }
            }.onSuccess { size ->
                mutableEvents.emit(
                    SyncEvent.Message(backupExportSuccess(size), long = true),
                )
            }.onFailure { error ->
                mutableEvents.emit(
                    SyncEvent.Message(backupExportFailure(error as? Exception ?: Exception(error)), long = true),
                )
            }
        }
    }

    fun suggestedBackupFileName(): String = backupExportFileName(LocalDateTime.now())

    fun reportBackupPickerFailure(export: Boolean, error: Exception) {
        val message = if (export) {
            "系统没有可用的文件保存器：${error.message ?: "请安装文件管理器"}"
        } else {
            "系统没有可用的文件选择器：${error.message ?: "请安装文件管理器"}"
        }
        mutableEvents.tryEmit(SyncEvent.Message(message, long = true))
    }

    fun importBackup(uri: Uri) {
        scope.launch {
            runCatching {
                val bytes = withContext(Dispatchers.IO) {
                    val input = appContext.contentResolver.openInputStream(uri)
                        ?: error("无法读取所选文件")
                    input.use(TaskBackup::readLimited)
                }
                withContext(Dispatchers.IO) { TaskBackup.decode(bytes) }
            }.onSuccess { payload ->
                mutableEvents.emit(SyncEvent.BackupDecoded(payload))
            }.onFailure { error ->
                mutableEvents.emit(
                    SyncEvent.Message(
                        backupImportFailure(error as? Exception ?: Exception(error)),
                        long = true,
                    ),
                )
            }
        }
    }

    fun mergeBackup(payload: TaskBackupPayload) {
        // Capture the workspace generation: if the account switches while the import runs,
        // TaskWorkspace.edit aborts instead of importing into the new workspace.
        val generation = TaskWorkspace.generation.value
        scope.launch {
            runCatching {
                TaskWorkspace.edit(generation) {
                    val existingIds = repository.all(includeDeleted = true)
                        .mapTo(mutableSetOf()) { it.id }
                    val newTasks = payload.tasks.filter { it.id !in existingIds }.map { task ->
                        // Imported tasks start as fresh local edits: server identity and conflict
                        // state from the exporting device must not leak into this account.
                        task.copy(
                            dirty = !task.deleted, serverVersion = 0, serverRevision = 0, restorePending = false,
                            httpRemoteJson = "", httpConflictRemoteJson = "", httpConflictRemoteDeleted = false,
                        )
                    }
                    val importedTasks = repository.insertMissing(newTasks)

                    val storedCategories = categoryStore.all()
                    val existingCategoryIds = storedCategories.mapTo(mutableSetOf()) { it.id }
                    val newCategories = payload.categories.filter { it.id !in existingCategoryIds }
                    val mergedCategories = storedCategories + newCategories
                    categoryStore.save(mergedCategories, markDirty = newCategories.isNotEmpty())

                    val storedProjects = projectStore.all()
                    val existingProjectIds = storedProjects.mapTo(mutableSetOf()) { it.id }
                    val newProjects = payload.projects.filter { it.id !in existingProjectIds }
                    val mergedProjects = storedProjects + newProjects
                    projectStore.save(mergedProjects)

                    val storedStatuses = kanbanStatusStore.all()
                    val existingStatusIds = storedStatuses.mapTo(mutableSetOf()) { it.projectId to it.id }
                    val newStatuses = payload.kanbanStatuses.filter {
                        (it.projectId to it.id) !in existingStatusIds
                    }
                    val mergedStatuses = (storedStatuses + newStatuses)
                        .sortedWith(compareBy<TaskKanbanStatus> { it.sort }.thenBy { it.id })
                    kanbanStatusStore.save(mergedStatuses)

                    val storedFolders = projectFolderStore.all()
                    val existingFolderIds = storedFolders.mapTo(mutableSetOf()) { it.id }
                    val newFolders = payload.projectFolders.filter { it.id !in existingFolderIds }
                    projectFolderStore.save(storedFolders + newFolders)

                    val storedFilters = taskFilterStore.all(includeDeleted = true)
                    val newFilters = payload.taskFilters.filter { filter ->
                        storedFilters.none { it.id == filter.id }
                    }
                    val mergedFilters = mergeSavedFilters(storedFilters, payload.taskFilters)
                    taskFilterStore.merge(mergedFilters, markDirty = mergedFilters != storedFilters)
                    OrganizerRepository(appContext).mergeBackup(payload.organizer)

                    mutableEvents.emit(SyncEvent.DataChanged)
                    newTasks.filterNot { it.deleted }.forEach {
                        NotificationScheduler.schedule(appContext, it)
                    }
                    // Imported reminders are local alarms; ask for notification permission on the
                    // first imported task that actually carries a reminder.
                    newTasks.firstOrNull { !it.deleted && it.hasReminderTimeConfiguration }
                        ?.let { mutableEvents.emit(SyncEvent.ReminderAccessRequested(it)) }
                    requestSync(manual = false)

                    BackupMergeSummary(
                        importedTasks = importedTasks,
                        categories = newCategories.size,
                        projects = newProjects.size,
                        kanbanStatuses = newStatuses.size,
                        filters = newFilters.size,
                        skippedTasks = payload.tasks.size - importedTasks,
                    ).description()
                }
            }.onSuccess { message ->
                mutableEvents.emit(SyncEvent.Message(message, long = true))
            }.onFailure { error ->
                mutableEvents.emit(
                    SyncEvent.Message(
                        backupRestoreFailure(error as? Exception ?: Exception(error)),
                        long = true,
                    ),
                )
            }
        }
    }

    fun resolveConflict(task: Task, useRemoteVersion: Boolean) {
        if (!task.hasHttpSyncConflict) return
        scope.launch {
            runCatching {
                val remote = HttpSyncClient(appContext).decodeRemoteTask(
                    task.httpConflictRemoteJson, task.serverRevision, task,
                )
                val deleted = task.httpConflictRemoteDeleted || remote.deleted
                val updated = when {
                    useRemoteVersion && deleted -> {
                        val remoteHasPurgedAt = runCatching {
                            org.json.JSONObject(task.httpConflictRemoteJson).has("purgedAt")
                        }.getOrDefault(false)
                        // Remote deletion wins, but only a server that knows purgedAt may move the
                        // row out of the trash.
                        task.markDeleted(remote.deletedAt ?: remote.updatedAt, pending = false)
                            .copy(serverVersion = remote.serverVersion, httpRemoteJson = remote.httpRemoteJson,
                                purgedAt = if (remoteHasPurgedAt) remote.purgedAt else task.purgedAt,
                                httpConflictRemoteJson = "", httpConflictRemoteDeleted = false)
                    }
                    useRemoteVersion -> remote
                    // Both sides deleted: keep the tombstone but adopt server version metadata.
                    task.deleted && deleted -> task.copy(
                        serverVersion = remote.serverVersion, httpRemoteJson = remote.httpRemoteJson,
                        dirty = false, httpConflictRemoteJson = "", httpConflictRemoteDeleted = false,
                    )
                    // Keep local content and mark dirty so the next sync writes it back.
                    else -> task.copy(
                        serverVersion = remote.serverVersion, httpRemoteJson = remote.httpRemoteJson,
                        restorePending = deleted && !task.deleted, dirty = true,
                        httpConflictRemoteJson = "", httpConflictRemoteDeleted = false,
                    )
                }
                repository.save(updated)
                if (updated.deleted) NotificationScheduler.cancel(appContext, updated.id)
                else if (!updated.completed) NotificationScheduler.schedule(appContext, updated)
            }.onSuccess {
                NotificationScheduler.cancel(appContext, task.id)
                mutableEvents.emit(SyncEvent.DataChanged)
                repository.all().forEach {
                    NotificationScheduler.schedule(appContext, it)
                }
                requestSync(manual = false)
                val remaining = repository.all(includeDeleted = true)
                    .any { it.hasHttpSyncConflict }
                if (!remaining) mutableEvents.emit(SyncEvent.ConflictQueueCleared)
                mutableEvents.emit(
                    SyncEvent.Message(conflictResolvedMessage(useRemoteVersion), long = true),
                )
            }.onFailure { error ->
                mutableEvents.emit(
                    SyncEvent.Message(
                        error.message ?: "解决冲突失败",
                        long = true,
                    ),
                )
            }
        }
    }

    fun reloadStoredState() {
        val httpConfigured = httpSettings.isConfigured()
        mutableState.update {
            it.copy(
                lastSyncAt = if (httpConfigured) {
                    httpSettings.lastSyncAt()
                } else {
                    s3Settings.lastSyncAt()
                },
                syncStatus = if (httpConfigured) {
                    httpSettings.lastSyncStatus()
                } else {
                    s3Settings.lastSyncStatus()
                },
                accountEmail = httpSettings.accountEmail(),
                accountDisplayName = httpSettings.accountDisplayName(),
                workspaceName = httpSettings.workspaceName(),
            )
        }
    }

    suspend fun clearInvalidatedSessionIfNeeded() {
        if (!httpSettings.consumeSessionInvalidation()) return
        SyncWorkScheduler.refresh(appContext)
        reloadStoredAccount()
    }

    fun close() {
        scope.cancel()
    }

    private fun loadInitialState(): SyncUiState {
        val httpConfigured = httpSettings.isConfigured()
        return SyncUiState(
            lastSyncAt = if (httpConfigured) {
                httpSettings.lastSyncAt()
            } else {
                s3Settings.lastSyncAt()
            },
            syncStatus = if (httpConfigured) {
                httpSettings.lastSyncStatus()
            } else {
                s3Settings.lastSyncStatus()
            },
            accountEmail = httpSettings.accountEmail(),
            accountDisplayName = httpSettings.accountDisplayName(),
            workspaceName = httpSettings.workspaceName(),
        )
    }

    private fun currentConfiguration(): SyncConfiguration = SyncConfiguration(
        httpConfigured = httpSettings.isConfigured(),
        httpAutoSync = httpSettings.autoSyncEnabled(),
        s3Configured = s3Settings.isConfigured(),
        s3AutoSync = s3Settings.autoSyncEnabled(),
        httpServerConfigured = httpSettings.hasServerUrl(),
    )

    private fun updateSyncingMessage(message: String) {
        mutableState.update { it.copy(syncingMessage = message) }
    }

    private fun reloadStoredAccount() {
        mutableState.update {
            it.copy(
                accountEmail = httpSettings.accountEmail(),
                accountDisplayName = httpSettings.accountDisplayName(),
                workspaceName = httpSettings.workspaceName(),
            )
        }
    }

    private suspend fun hasUnsyncedAccountData(): Boolean {
        val tasks = repository.all(includeDeleted = true)
        return tasks.any { it.dirty && (!it.deleted || it.serverVersion > 0) } ||
            OrganizerRepository(appContext).hasPendingEdits() ||
            categoryStore.hasPendingEdits() ||
            taskFilterStore.hasPendingEdits()
    }

    private fun offlineAccountDetail(
        error: Exception?,
        conflicts: Int,
        hasUnsyncedData: Boolean,
    ): String = error?.message?.takeIf { it.isNotBlank() }
        ?: if (conflicts > 0 || hasUnsyncedData) {
            QhInteractionRules.accountOfflinePendingDetail
        } else {
            QhInteractionRules.accountOfflineDefaultDetail
        }

    private suspend fun clearLocalAccountData(requireSynced: Boolean) = TaskWorkspace.clear {
        // requireSynced guards normal logout/switch; forced actions pass false after the user has
        // explicitly accepted the risk of dropping unsynced edits.
        val rows = repository.all(includeDeleted = true)
        if (requireSynced) {
            check(!hasUnsyncedAccountData()) {
                "原账号还有待同步编辑。请先登录原账号并完成同步，再切换或退出。"
            }
        }
        val localTaskIds = rows.map { it.id }
        withContext(Dispatchers.IO) {
            runCatching { repository.close() }
            ExternalCalendarStore(appContext).let { store ->
                runCatching { store.clearAll() }
                runCatching { store.close() }
            }
            listOf(
                "task_categories",
                "task_projects",
                "project_folders",
                "task_kanban_statuses",
                "task_filters",
                "task_ui_state",
            ).forEach { name ->
                appContext.getSharedPreferences(name, Context.MODE_PRIVATE)
                    .edit()
                    .clear()
                    .commit()
            }
            appContext.deleteDatabase("qinghui_tasks.db")
        }
        localTaskIds.forEach { NotificationScheduler.cancel(appContext, it) }
        com.qinghui.tasks.data.TaskEvents.notifyChanged(appContext)
        mutableState.update {
            it.copy(accountEmail = "", accountDisplayName = "", workspaceName = "")
        }
        mutableEvents.emit(SyncEvent.DataChanged)
    }
}
