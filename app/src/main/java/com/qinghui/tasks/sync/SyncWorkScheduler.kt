package com.qinghui.tasks.sync

import android.content.Context
import com.qinghui.tasks.interaction.QhControlPolicy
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
        val s3 = S3SettingsStore(appContext)
        val http = HttpSettingsStore(appContext)
        val configured = shouldRunAutomaticSync(
            hasBoundAccount = http.hasBoundAccount(),
            httpConfigured = http.isConfigured(),
            httpAutoSync = http.autoSyncEnabled(),
            s3Configured = s3.isConfigured(),
            s3AutoSync = s3.autoSyncEnabled(),
            httpServerConfigured = http.hasServerUrl(),
        )
        val workManager = WorkManager.getInstance(appContext)
        if (!configured) {
            workManager.cancelUniqueWork(WORK_NAME)
            workManager.cancelUniqueWork(IMMEDIATE_WORK_NAME)
            return
        }

        val request = PeriodicWorkRequestBuilder<BackgroundSyncWorker>(QhControlPolicy.syncBackgroundCycleMinutes("android").toLong(), TimeUnit.MINUTES)
            .setConstraints(
                Constraints.Builder()
                    .setRequiredNetworkType(NetworkType.CONNECTED)
                    .build(),
            )
            .build()
        // KEEP preserves the existing periodic schedule when settings change; only an explicit
        // disable cancels it, so re-configuring the account does not postpone the next run.
        workManager.enqueueUniquePeriodicWork(WORK_NAME, ExistingPeriodicWorkPolicy.KEEP, request)
    }

    fun requestImmediateSync(context: Context) {
        val appContext = context.applicationContext
        val s3 = S3SettingsStore(appContext)
        val http = HttpSettingsStore(appContext)
        val configured = shouldRunAutomaticSync(
            hasBoundAccount = http.hasBoundAccount(),
            httpConfigured = http.isConfigured(),
            httpAutoSync = http.autoSyncEnabled(),
            s3Configured = s3.isConfigured(),
            s3AutoSync = s3.autoSyncEnabled(),
            httpServerConfigured = http.hasServerUrl(),
        )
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
            // REPLACE collapses bursts of immediate requests into one pending run; the worker is
            // idempotent, so replacing an unstarted request is safe.
            ExistingWorkPolicy.REPLACE,
            request,
        )
    }
}
