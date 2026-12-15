package com.qinghui.tasks

import android.Manifest
import android.app.AlarmManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.util.Log
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.core.content.ContextCompat
import androidx.core.app.NotificationManagerCompat
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskRepository
import com.qinghui.tasks.data.TaskWorkspace
import com.qinghui.tasks.data.WorkspaceChangedException
import com.qinghui.tasks.notifications.NotificationScheduler
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext

internal class ReminderAccessController(
    private val requestOne: (Task) -> Unit,
    private val requestMany: (List<Task>) -> Unit,
) {
    fun request(task: Task) = requestOne(task)
    fun request(tasks: List<Task>) = requestMany(tasks)
}

@Composable
internal fun rememberReminderAccessController(
    context: Context,
    repository: TaskRepository,
    resumeVersion: Int,
): ReminderAccessController {
    val initialAccess = remember(context) { reminderAccessMask(context) }
    var observedAccess by remember { mutableIntStateOf(initialAccess) }
    var reconciledAccess by rememberSaveable { mutableIntStateOf(initialAccess) }
    fun readAccess() { observedAccess = reminderAccessMask(context) }

    // Settings can be opened outside the app's own permission flow.
    LaunchedEffect(resumeVersion) { readAccess() }
    LaunchedEffect(observedAccess, resumeVersion) {
        val access = observedAccess
        if (access == reconciledAccess) return@LaunchedEffect
        val generation = TaskWorkspace.generation.value
        try {
            TaskWorkspace.edit(generation) {
                withContext(Dispatchers.IO) {
                    for (task in repository.all()) {
                        ensureActive()
                        if (task.completed || task.isAbandoned || task.scheduleDate.isBlank() ||
                            !task.hasReminderTimeConfiguration
                        ) continue
                        runCatching { NotificationScheduler.schedule(context.applicationContext, task) }
                            .onFailure { Log.w("QinghuiReminder", "Could not re-arm reminder after access change", it) }
                    }
                }
            }
            reconciledAccess = access
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: WorkspaceChangedException) {
            // The new workspace manages its own alarms.
            reconciledAccess = access
        } catch (error: Exception) {
            Log.w("QinghuiReminder", "Could not reload reminder tasks", error)
        }
    }

    val alarmSettings = rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) {
        readAccess()
    }

    fun requestExactAlarmAccess() {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !alarmManager.canScheduleExactAlarms()) {
            val intent = Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM).apply {
                data = Uri.parse("package:${context.packageName}")
            }
            runCatching { alarmSettings.launch(intent) }
        }
    }

    val notificationPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        readAccess()
        if (granted) requestExactAlarmAccess()
    }

    fun request(task: Task) {
        if (!task.hasReminderTimeConfiguration) return
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) !=
            android.content.pm.PackageManager.PERMISSION_GRANTED
        ) {
            notificationPermission.launch(Manifest.permission.POST_NOTIFICATIONS)
            return
        }
        requestExactAlarmAccess()
    }

    return remember(context) {
        ReminderAccessController(
            requestOne = { task -> request(task) },
            requestMany = { tasks -> tasks.firstOrNull { it.hasReminderTimeConfiguration }?.let(::request) },
        )
    }
}

private fun reminderAccessMask(context: Context): Int {
    val notifications = NotificationManagerCompat.from(context).areNotificationsEnabled()
    val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
    val exact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarmManager.canScheduleExactAlarms()
    return (if (notifications) 1 else 0) or (if (exact) 2 else 0)
}
