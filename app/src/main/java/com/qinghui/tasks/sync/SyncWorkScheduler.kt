package com.qinghui.tasks.sync

import android.content.Context
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import java.util.concurrent.TimeUnit

object SyncWorkScheduler {
    private const val WORK_NAME = "qinghui-periodic-sync"
    private const val IMMEDIATE_WORK_NAME = "qinghui-immediate-sync"

    fun refresh(context: Context) {
        val appContext = context.applicationContext
        val siyuan = SiyuanSettingsStore(appContext)
        val http = HttpSettingsStore(appContext)
        val legacyConfigured = (siyuan.baseUrl().isNotBlank() && siyuan.token().isNotBlank()) || S3SettingsStore(appContext).isConfigured()
        val configured = if (http.hasBoundAccount() || http.isConfigured()) {
            http.isConfigured() && http.autoSyncEnabled()
        } else {
            siyuan.autoSyncEnabled() && legacyConfigured
        }
        val workManager = WorkManager.getInstance(appContext)
        if (!configured) {
            workManager.cancelUniqueWork(WORK_NAME)
            workManager.cancelUniqueWork(IMMEDIATE_WORK_NAME)
            return
        }

        val request = PeriodicWorkRequestBuilder<BackgroundSyncWorker>(15, TimeUnit.MINUTES)
            .setConstraints(
                Constraints.Builder()
                    .setRequiredNetworkType(NetworkType.CONNECTED)
                    .build(),
            )
            .build()
        workManager.enqueueUniquePeriodicWork(WORK_NAME, ExistingPeriodicWorkPolicy.KEEP, request)
    }

    fun requestImmediateSync(context: Context) {
        val appContext = context.applicationContext
        val siyuan = SiyuanSettingsStore(appContext)
        val http = HttpSettingsStore(appContext)
        val configured = if (http.hasBoundAccount() || http.isConfigured()) {
            http.isConfigured() && http.autoSyncEnabled()
        } else {
            siyuan.autoSyncEnabled() &&
                ((siyuan.baseUrl().isNotBlank() && siyuan.token().isNotBlank()) || S3SettingsStore(appContext).isConfigured())
        }
        if (!configured) return
        val request = OneTimeWorkRequestBuilder<BackgroundSyncWorker>()
            .setConstraints(
                Constraints.Builder()
                    .setRequiredNetworkType(NetworkType.CONNECTED)
                    .build(),
            )
            .build()
        WorkManager.getInstance(appContext).enqueueUniqueWork(
            IMMEDIATE_WORK_NAME,
            ExistingWorkPolicy.REPLACE,
            request,
        )
    }
}
