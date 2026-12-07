package com.qinghui.tasks.sync

import com.qinghui.tasks.data.TaskBackupPayload
import com.qinghui.tasks.interaction.QhInteractionRules
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter

internal const val DEFAULT_SYNCING_MESSAGE = "正在同步思源任务…"

internal data class SyncUiState(
    val syncing: Boolean = false,
    val manualSyncing: Boolean = false,
    val syncingMessage: String = DEFAULT_SYNCING_MESSAGE,
    val syncStatus: String = "",
    val lastSyncAt: Long = 0L,
    val accountEmail: String = "",
    val accountDisplayName: String = "",
    val workspaceName: String = "",
    val firstLoginMergePrompt: FirstLoginMergePrompt? = null,
    val offlineAccountAction: OfflineAccountAction? = null,
)

internal enum class OfflineAccountAction {
    Logout,
    Switch,
}

internal data class FirstLoginMergePrompt(
    val email: String,
    val localTaskCount: Int,
)

internal data class SyncConfiguration(
    val httpConfigured: Boolean,
    val httpAutoSync: Boolean,
    val siyuanConfigured: Boolean,
    val siyuanAutoSync: Boolean,
    val s3Configured: Boolean,
)

internal enum class SyncRequestDecision {
    Run,
    Ignore,
    ShowConfigurationHint,
}

internal fun SyncConfiguration.decideSyncRequest(manual: Boolean): SyncRequestDecision {
    if (manual) {
        return if (httpConfigured || siyuanConfigured || s3Configured) {
            SyncRequestDecision.Run
        } else {
            SyncRequestDecision.ShowConfigurationHint
        }
    }
    if (httpConfigured) {
        return if (httpAutoSync) SyncRequestDecision.Run else SyncRequestDecision.Ignore
    }
    if (!siyuanAutoSync) return SyncRequestDecision.Ignore
    return if (siyuanConfigured || s3Configured) SyncRequestDecision.Run else SyncRequestDecision.Ignore
}

internal data class SyncStatusReport(
    val summaries: List<String> = emptyList(),
    val failures: List<String> = emptyList(),
) {
    fun addSummary(summary: String): SyncStatusReport = copy(summaries = summaries + summary)

    fun addFailure(failure: String): SyncStatusReport = copy(failures = failures + failure)

    fun status(): String {
        if (failures.isEmpty()) return "同步完成：${summaries.joinToString("；")}"
        val partial = summaries.takeIf { it.isNotEmpty() }
            ?.let { "；已完成：${it.joinToString("；")}" }
            .orEmpty()
        return "同步失败：${failures.joinToString("；")}$partial"
    }
}

internal fun httpSyncSummary(
    pulled: Int,
    pushed: Int,
    duplicates: Int,
    conflicts: Int,
): String = "服务器拉取 $pulled、推送 $pushed、重复 $duplicates、冲突 $conflicts"

internal fun externalCalendarSyncSummary(subscriptions: Int, events: Int): String =
    "外部日历 $subscriptions 个订阅、$events 条日程"

internal fun siyuanSyncSummary(
    pulled: Int,
    pushed: Int,
    deleted: Int,
    conflicts: Int,
): String = "思源拉取 $pulled、推送 $pushed、删除 $deleted、冲突 $conflicts"

internal fun s3SyncSummary(pulled: Int, pushed: Int): String = "S3 拉取 $pulled、推送 $pushed"

internal fun syncFailureMessage(error: Exception): String =
    "同步失败：${error.message ?: "请检查网络和同步设置"}"

internal fun offlineAccountSyncFailure(action: OfflineAccountAction, detail: String?): String {
    val actionText = when (action) {
        OfflineAccountAction.Logout -> "退出"
        OfflineAccountAction.Switch -> "切换"
    }
    return QhInteractionRules.accountOfflineMessage(actionText, detail.orEmpty())
}

internal fun s3ConnectionFailure(error: Exception): String =
    "S3 连接失败：${error.message ?: "请检查网络和设置"}"

internal fun siyuanConnectionFailure(error: Exception): String =
    "连接失败：${error.message ?: "请检查网络和思源设置"}"

internal fun siyuanConnectionStatus(
    taskCount: Int,
    projectCount: Int,
    categoryCount: Int,
    kanbanStatusCount: Int,
    reminderFileMissing: Boolean,
): String = if (reminderFileMissing) {
    "连接成功：reminder.json 尚不存在；清单 $projectCount，分类 $categoryCount，看板状态 $kanbanStatusCount"
} else {
    "连接成功：任务 $taskCount，清单 $projectCount，分类 $categoryCount，看板状态 $kanbanStatusCount"
}

internal fun authenticationSuccessStatus(register: Boolean, email: String): String =
    if (register) "账号已创建：$email" else "已登录：$email"

internal fun requiresFirstLoginMerge(
    previousEmail: String,
    register: Boolean,
    localTaskCount: Int,
): Boolean = previousEmail.isBlank() && !register && localTaskCount > 0

internal fun authenticationFailureStatus(register: Boolean, error: Exception): String =
    if (register) {
        "注册失败：${error.message ?: "请检查邮箱、密码和服务器"}"
    } else {
        "登录失败：${error.message ?: "请检查邮箱、密码和服务器"}"
    }

internal fun logoutFailureStatus(error: Exception): String =
    "退出失败：${error.message ?: "请先完成同步后重试"}"


internal fun backupExportFileName(now: LocalDateTime): String =
    "清辉清单备份-${now.format(DateTimeFormatter.ofPattern("yyyyMMdd-HHmm"))}.json"

internal fun backupExportSuccess(sizeBytes: Int): String = "备份已导出（${sizeBytes / 1024} KB）"

internal fun backupExportFailure(error: Exception): String =
    "导出失败：${error.message ?: "无法写入文件"}"

internal fun backupImportFailure(error: Exception): String =
    "无法导入：${error.message ?: "备份文件无效"}"

internal fun backupRestoreFailure(error: Exception): String =
    "恢复失败：${error.message ?: "写入本机数据失败"}"

internal data class BackupPayloadCounts(
    val tasks: Int,
    val categories: Int,
    val projects: Int,
    val kanbanStatuses: Int,
    val filters: Int,
) {
    fun description(): String =
        "包含任务 $tasks 条、分类 $categories 个、清单 $projects 个、看板状态 $kanbanStatuses 个、筛选器 $filters 个。"
}

internal fun TaskBackupPayload.backupCounts(): BackupPayloadCounts = BackupPayloadCounts(
    tasks = tasks.size,
    categories = categories.size,
    projects = projects.size,
    kanbanStatuses = kanbanStatuses.size,
    filters = taskFilters.size,
)

internal data class BackupMergeSummary(
    val importedTasks: Int,
    val categories: Int,
    val projects: Int,
    val kanbanStatuses: Int,
    val filters: Int,
    val skippedTasks: Int,
) {
    fun description(): String =
        "已补入 $importedTasks 条任务、$categories 个分类、$projects 个清单、$kanbanStatuses 个看板状态和 $filters 个筛选器；跳过 $skippedTasks 条已存在任务。"
}

internal fun conflictResolvedMessage(useRemoteVersion: Boolean): String =
    if (useRemoteVersion) "已采用远端版本" else "已保留手机版本，下一次同步会写回"
