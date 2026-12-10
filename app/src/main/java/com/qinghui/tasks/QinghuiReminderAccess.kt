package com.qinghui.tasks

import android.Manifest
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.core.content.ContextCompat
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskRepository
import com.qinghui.tasks.notifications.NotificationScheduler
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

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
    scope: CoroutineScope,
): ReminderAccessController {
    val alarmSettings = rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) {
        scope.launch {
            repository.all().forEach { NotificationScheduler.schedule(context, it) }
        }
    }

    fun requestExactAlarmAccess() {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as android.app.AlarmManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !alarmManager.canScheduleExactAlarms()) {
            val intent = Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM).apply {
                data = Uri.parse("package:${context.packageName}")
            }
            runCatching { alarmSettings.launch(intent) }
        }
    }

    val notificationPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (granted) {
            scope.launch {
                repository.all().forEach { NotificationScheduler.schedule(context, it) }
                requestExactAlarmAccess()
            }
        }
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

    return remember(context, repository, scope) {
        ReminderAccessController(
            requestOne = { task -> request(task) },
            requestMany = { tasks -> tasks.forEach(::request) },
        )
    }
}
