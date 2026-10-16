package com.qinghui.tasks.sync

import android.content.Context
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import java.util.concurrent.TimeUnit

object SyncWorkScheduler {
    private const val WORK_NAME = "qinghui-periodic-sync"

    fun refresh(context: Context) {
        val appContext = context.applicationContext
        val siyuan = SiyuanSettingsStore(appContext)
        val configured = (siyuan.baseUrl().isNotBlank() && siyuan.token().isNotBlank()) || S3SettingsStore(appContext).isConfigured()
        val workManager = WorkManager.getInstance(appContext)
        if (!siyuan.autoSyncEnabled() || !configured) {
            workManager.cancelUniqueWork(WORK_NAME)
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
}
