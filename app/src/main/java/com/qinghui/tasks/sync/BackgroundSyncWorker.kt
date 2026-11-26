package com.qinghui.tasks.sync

import android.content.Context
import android.content.Intent
import androidx.work.CoroutineWorker
import androidx.work.WorkerParameters
import com.qinghui.tasks.MainActivity
import com.qinghui.tasks.data.TaskRepository
import com.qinghui.tasks.notifications.NotificationScheduler
import kotlinx.coroutines.CancellationException

class BackgroundSyncWorker(
    context: Context,
    parameters: WorkerParameters,
) : CoroutineWorker(context, parameters) {
    override suspend fun doWork(): Result {
        val siyuanSettings = SiyuanSettingsStore(applicationContext)
        val httpSettings = HttpSettingsStore(applicationContext)
        val httpConfigured = httpSettings.isConfigured()
        if (!httpConfigured && httpSettings.hasBoundAccount()) return Result.success()
        if (!httpConfigured && !siyuanSettings.autoSyncEnabled()) return Result.success()
        if (httpConfigured && !httpSettings.autoSyncEnabled()) return Result.success()
        val siyuanConfigured = siyuanSettings.baseUrl().isNotBlank() && siyuanSettings.token().isNotBlank()
        val s3Configured = S3SettingsStore(applicationContext).isConfigured()
        if (!httpConfigured && !siyuanConfigured && !s3Configured) return Result.success()

        val summaries = mutableListOf<String>()
        val failures = mutableListOf<String>()
        SyncCoordinator.withLock {
            if (httpConfigured) {
                try {
                    val result = HttpSyncClient(applicationContext).sync()
                    summaries += "服务器拉取 ${result.pulled}、推送 ${result.pushed}、重复 ${result.duplicates}、冲突 ${result.conflicts}"
                } catch (cancelled: CancellationException) {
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
            } else {
                if (siyuanConfigured) {
                    try {
                        val result = SiyuanSyncClient(applicationContext).sync()
                        result.categories?.let { TaskCategoryStore(applicationContext).save(it) }
                        result.projects?.let { TaskProjectStore(applicationContext).save(it) }
                        result.projectFolders?.let { ProjectFolderStore(applicationContext).save(it) }
                        result.kanbanStatuses?.let { TaskKanbanStatusStore(applicationContext).save(it) }
                        summaries += "思源拉取 ${result.pulled}、推送 ${result.pushed}、删除 ${result.deleted}、冲突 ${result.conflicts}"
                    } catch (cancelled: CancellationException) {
                        throw cancelled
                    } catch (error: Exception) {
                        failures += "思源：${error.message ?: "同步失败"}"
                    }
                }
                if (s3Configured) {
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
            siyuanSettings.recordSyncCompleted(System.currentTimeMillis())
            siyuanSettings.recordSyncStatus(status)
        }
        applicationContext.sendBroadcast(
            Intent(MainActivity.ACTION_REMOTE_SYNC_COMPLETED).setPackage(applicationContext.packageName),
        )
        return if (failures.isEmpty() || runAttemptCount >= 4) Result.success() else Result.retry()
    }
}
