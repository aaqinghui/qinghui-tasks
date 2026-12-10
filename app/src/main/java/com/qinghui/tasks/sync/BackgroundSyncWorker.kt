// Background counterpart of SyncController. It follows the active account first: HTTP sync plus
// external calendars when a server is configured, otherwise S3 auto sync. Reminders are reconciled
// after every run, and failures retry only up to the shared policy bound.
// Harmony counterpart: harmony/entry/src/main/ets/workscheduler/BackgroundSyncAbility.ets.
package com.qinghui.tasks.sync

import android.content.Context
import android.content.Intent
import androidx.work.CoroutineWorker
import androidx.work.WorkerParameters
import com.qinghui.tasks.interaction.QhControlPolicy
import com.qinghui.tasks.MainActivity
import com.qinghui.tasks.data.TaskRepository
import com.qinghui.tasks.notifications.NotificationScheduler
import kotlinx.coroutines.CancellationException

class BackgroundSyncWorker(
    context: Context,
    parameters: WorkerParameters,
) : CoroutineWorker(context, parameters) {
    override suspend fun doWork(): Result {
        val httpSettings = HttpSettingsStore(applicationContext)
        val s3Settings = S3SettingsStore(applicationContext)
        val httpConfigured = httpSettings.isConfigured()
        // Return success (not failure) when nothing should sync: retrying would only burn battery.
        if (!httpConfigured && httpSettings.hasBoundAccount()) return Result.success()
        if (!httpConfigured && !s3Settings.autoSyncEnabled()) return Result.success()
        if (httpConfigured && !httpSettings.autoSyncEnabled()) return Result.success()
        val s3Configured = s3Settings.isConfigured()
        if (!httpConfigured && !s3Configured) return Result.success()

        val summaries = mutableListOf<String>()
        val failures = mutableListOf<String>()
        SyncCoordinator.withLock {
            if (httpConfigured) {
                try {
                    val result = HttpSyncClient(applicationContext).sync()
                    summaries += httpSyncSummary(result.pulled, result.pushed, result.duplicates, result.conflicts)
                } catch (cancelled: CancellationException) {
                    // Coroutine cancellation (WorkManager stop) must propagate, not be recorded as a
                    // sync failure; the remaining blocks use the same rule.
                    throw cancelled
                } catch (error: Exception) {
                    failures += "服务器：${error.message ?: "同步失败"}"
                }
                try {
                    val result = ExternalCalendarSyncClient(applicationContext).syncAll()
                    summaries += "外部日历 ${result.subscriptions} 个订阅、${result.events} 条日程"
                } catch (cancelled: CancellationException) {
                    throw cancelled
                } catch (error: Exception) {
                    failures += "外部日历：${error.message ?: "同步失败"}"
                }
            } else if (s3Configured) {
                try {
                    val result = S3SyncClient(applicationContext).sync()
                    summaries += "S3 拉取 ${result.pulled}、推送 ${result.pushed}"
                } catch (cancelled: CancellationException) {
                    throw cancelled
                } catch (error: Exception) {
                    failures += "S3：${error.message ?: "同步失败"}"
                }
            }
        }

        val repository = TaskRepository(applicationContext)
        val rows = try {
            repository.all(includeDeleted = true)
        } finally {
            repository.close()
        }
        rows.forEach { task ->
            if (task.deleted) NotificationScheduler.cancel(applicationContext, task.id)
            else NotificationScheduler.schedule(applicationContext, task)
        }

        val status = if (failures.isEmpty()) {
            "后台同步完成：${summaries.joinToString("；")}"
        } else {
            "后台同步失败：${failures.joinToString("；")}" + if (summaries.isNotEmpty()) "；已完成：${summaries.joinToString("；")}" else ""
        }
        if (httpConfigured) {
            httpSettings.recordSyncStatus(status)
        } else {
            s3Settings.recordSyncCompleted(System.currentTimeMillis())
            s3Settings.recordSyncStatus(status)
        }
        applicationContext.sendBroadcast(
            Intent(MainActivity.ACTION_REMOTE_SYNC_COMPLETED).setPackage(applicationContext.packageName),
        )
        // Failure retries are bounded by the shared policy; after the last attempt report success so
        // WorkManager stops instead of rescheduling forever.
        return if (failures.isEmpty() || runAttemptCount >= QhControlPolicy.syncMaxRetries) Result.success() else Result.retry()
    }
}
