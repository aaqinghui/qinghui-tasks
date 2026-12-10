// Pure presentation helpers for the sync UI. Policy-driven wording, thresholds and merge decisions
// come from QhControlPolicy/QhInteractionRules; the remaining sync summaries live here so Android
// and Harmony produce identical status text. Keep platform layout out of this file.
package com.qinghui.tasks.sync

import com.qinghui.tasks.data.TaskBackupPayload
import com.qinghui.tasks.interaction.QhControlPolicy
import com.qinghui.tasks.interaction.QhInteractionRules
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter

internal const val DEFAULT_SYNCING_MESSAGE = "正在同步任务…"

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
    val s3Configured: Boolean,
    val s3AutoSync: Boolean,
    val httpServerConfigured: Boolean = httpConfigured,
)

internal enum class SyncRequestDecision {
    Run,
    Ignore,
    ShowConfigurationHint,
}

internal fun SyncConfiguration.decideSyncRequest(manual: Boolean): SyncRequestDecision {
    // A manual request ignores auto-sync switches; it only needs some configured channel. Automatic
    // requests follow the active channel's switch.
    if (manual) {
        return if (httpConfigured || s3Configured) {
            SyncRequestDecision.Run
        } else {
            SyncRequestDecision.ShowConfigurationHint
        }
    }
    if (httpConfigured) {
        return if (httpAutoSync) SyncRequestDecision.Run else SyncRequestDecision.Ignore
    }
    if (QhControlPolicy.syncHttpConfiguredExclusive && httpServerConfigured) {
        return SyncRequestDecision.Ignore
    }
    return if (s3AutoSync && s3Configured) SyncRequestDecision.Run else SyncRequestDecision.Ignore
}

/**
 * Background work follows the active account first; S3 auto sync only applies when no account is bound.
 */
internal fun shouldRunAutomaticSync(
    hasBoundAccount: Boolean,
    httpConfigured: Boolean,
    httpAutoSync: Boolean,
    s3Configured: Boolean,
    s3AutoSync: Boolean,
    httpServerConfigured: Boolean = httpConfigured,
): Boolean {
    if (QhControlPolicy.syncHttpConfiguredExclusive && httpServerConfigured) {
        return httpConfigured && httpAutoSync
    }
    if (hasBoundAccount || httpConfigured) return httpConfigured && httpAutoSync
    return s3Configured && s3AutoSync
}

internal data class SyncStatusReport(
    val summaries: List<String> = emptyList(),
    val failures: List<String> = emptyList(),
) {
    fun addSummary(summary: String): SyncStatusReport = copy(summaries = summaries + summary)

    fun addFailure(failure: String): SyncStatusReport = copy(failures = failures + failure)

    fun status(): String {
        if (failures.isEmpty()) {
            return QhControlPolicy.syncSummaryPrefix + summaries.joinToString("；")
        }
        val partial = summaries.takeIf { it.isNotEmpty() }
            ?.let { "；已完成：${it.joinToString("；")}" }
            .orEmpty()
        return QhControlPolicy.syncFailurePrefix + failures.joinToString("；") + partial
    }
}

internal fun httpSyncSummary(
    pulled: Int,
    pushed: Int,
    duplicates: Int,
    conflicts: Int,
): String {
    val template = if (conflicts > 0) {
        QhControlPolicy.syncHttpSummaryTemplate
    } else {
        QhControlPolicy.syncHttpSummaryTemplateNoConflicts
    }
    return template
        .replace("{pull}", pulled.toString())
        .replace("{push}", pushed.toString())
        .replace("{conflicts}", conflicts.toString())
}

internal fun externalCalendarSyncSummary(subscriptions: Int, events: Int): String =
    "外部日历 $subscriptions 个订阅、$events 条日程"

internal fun s3SyncSummary(pulled: Int, pushed: Int): String = "S3 拉取 $pulled、推送 $pushed"

internal fun syncFailureMessage(error: Exception): String =
    QhControlPolicy.syncFailureTemplate.replace(
        "{reason}",
        error.message ?: "请检查网络和同步设置",
    )

internal fun offlineAccountSyncFailure(action: OfflineAccountAction, detail: String?): String {
    val actionText = when (action) {
        OfflineAccountAction.Logout -> "退出"
        OfflineAccountAction.Switch -> "切换"
    }
    return QhInteractionRules.accountOfflineMessage(actionText, detail.orEmpty())
}

internal fun s3ConnectionFailure(error: Exception): String =
    "S3 连接失败：${error.message ?: "请检查网络和设置"}"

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
