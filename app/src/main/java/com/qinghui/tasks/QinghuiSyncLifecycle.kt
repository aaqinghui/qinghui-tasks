package com.qinghui.tasks

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.widget.Toast
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.core.content.ContextCompat
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.design.showQhSnackbar
import com.qinghui.tasks.interaction.QhInteractionRules
import com.qinghui.tasks.sync.SyncController
import com.qinghui.tasks.sync.SyncEvent
import com.qinghui.tasks.sync.SyncWorkScheduler
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

@Composable
internal fun QinghuiSyncLifecycleEffects(
    activity: MainActivity?,
    context: Context,
    scope: CoroutineScope,
    workspaceGeneration: Long,
    syncController: SyncController,
    externalCalendarController: ExternalCalendarController,
    snackbarHostState: SnackbarHostState,
    settingsShellState: SettingsShellHostState,
    onRefresh: suspend () -> Unit,
    onOrganizerRefresh: () -> Unit,
    onReminderAccess: (Task) -> Unit,
) {
    LaunchedEffect(activity?.resumeVersion) {
        if ((activity?.resumeVersion ?: 0) > 1) {
            syncController.clearInvalidatedSessionIfNeeded()
            onRefresh()
            syncController.requestSync(manual = false)
        }
    }

    LaunchedEffect(workspaceGeneration) {
        syncController.clearInvalidatedSessionIfNeeded()
        onRefresh()
        SyncWorkScheduler.refresh(context)
        syncController.requestSync(manual = false)
    }

    DisposableEffect(syncController) {
        onDispose { syncController.close() }
    }
    DisposableEffect(externalCalendarController) {
        onDispose { externalCalendarController.close() }
    }

    LaunchedEffect(externalCalendarController) {
        externalCalendarController.events.collect { event ->
            when (event) {
                is ExternalCalendarUiEvent.Message -> Toast.makeText(
                    context,
                    event.text,
                    if (event.long) Toast.LENGTH_LONG else Toast.LENGTH_SHORT,
                ).show()
            }
        }
    }

    DisposableEffect(context, workspaceGeneration) {
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(receiverContext: Context?, intent: Intent?) {
                scope.launch {
                    syncController.clearInvalidatedSessionIfNeeded()
                    onRefresh()
                    if (intent?.action == MainActivity.ACTION_REMOTE_SYNC_COMPLETED) {
                        onOrganizerRefresh()
                        syncController.reloadStoredState()
                    }
                }
            }
        }
        val syncActions = IntentFilter(MainActivity.ACTION_TASKS_CHANGED).apply {
            addAction(MainActivity.ACTION_REMOTE_SYNC_COMPLETED)
        }
        ContextCompat.registerReceiver(
            context,
            receiver,
            syncActions,
            ContextCompat.RECEIVER_NOT_EXPORTED,
        )
        onDispose { runCatching { context.unregisterReceiver(receiver) } }
    }

    LaunchedEffect(syncController, workspaceGeneration) {
        syncController.events.collect { event ->
            when (event) {
                SyncEvent.DataChanged -> {
                    onRefresh()
                    onOrganizerRefresh()
                }
                is SyncEvent.Message -> {
                    Toast.makeText(
                        context,
                        event.text,
                        if (event.long) Toast.LENGTH_LONG else Toast.LENGTH_SHORT,
                    ).show()
                }
                SyncEvent.TaskPullNeedsAccount -> scope.launch {
                    val result = snackbarHostState.showQhSnackbar(
                        message = "登录清辉服务器后可同步任务。",
                        actionLabel = "同步设置",
                        durationMillis = QhInteractionRules.shortFeedbackMillis,
                    )
                    if (result == SnackbarResult.ActionPerformed) {
                        settingsShellState.dispatch(SettingsNavigationAction.OpenSettings)
                        settingsShellState.dispatch(SettingsNavigationAction.OpenSyncAndBackup)
                        settingsShellState.dispatch(SettingsNavigationAction.OpenHttpServer)
                    }
                }
                is SyncEvent.TaskPullFailed -> scope.launch {
                    snackbarHostState.showQhSnackbar(
                        message = event.text,
                        durationMillis = QhInteractionRules.shortFeedbackMillis,
                    )
                }
                is SyncEvent.BackupDecoded -> Unit
                is SyncEvent.ReminderAccessRequested -> onReminderAccess(event.task)
                SyncEvent.HttpAuthenticationCompleted ->
                    settingsShellState.dispatch(
                        SettingsNavigationAction.HttpAuthenticationCompleted,
                    )
                SyncEvent.ConflictQueueCleared ->
                    settingsShellState.dispatch(
                        SettingsNavigationAction.ConflictQueueCleared,
                    )
            }
        }
    }
}
