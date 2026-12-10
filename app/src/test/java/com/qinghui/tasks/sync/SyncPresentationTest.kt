package com.qinghui.tasks.sync

import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskBackupPayload
import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.LocalDateTime

class SyncPresentationTest {
    @Test
    fun firstLoginPromptsOnlyForExistingAccountsWithLocalTasks() {
        assertEquals(true, requiresFirstLoginMerge("", register = false, localTaskCount = 3))
        assertEquals(false, requiresFirstLoginMerge("", register = true, localTaskCount = 3))
        assertEquals(false, requiresFirstLoginMerge("", register = false, localTaskCount = 0))
        assertEquals(false, requiresFirstLoginMerge("owner@example.com", register = false, localTaskCount = 3))
    }

    @Test
    fun requestDecisionPreservesAutomaticSyncPriority() {
        val http = SyncConfiguration(
            httpConfigured = true,
            httpAutoSync = false,
            s3Configured = true,
            s3AutoSync = true,
        )
        assertEquals(SyncRequestDecision.Ignore, http.decideSyncRequest(manual = false))
        assertEquals(SyncRequestDecision.Run, http.decideSyncRequest(manual = true))

        val s3Only = SyncConfiguration(
            httpConfigured = false,
            httpAutoSync = false,
            s3Configured = true,
            s3AutoSync = true,
        )
        assertEquals(SyncRequestDecision.Run, s3Only.decideSyncRequest(manual = false))
        assertEquals(SyncRequestDecision.Run, s3Only.decideSyncRequest(manual = true))
        assertEquals(
            SyncRequestDecision.Ignore,
            s3Only.copy(s3AutoSync = false).decideSyncRequest(manual = false),
        )
        assertEquals(
            SyncRequestDecision.Ignore,
            s3Only.copy(s3Configured = false).decideSyncRequest(manual = false),
        )
    }

    @Test
    fun backgroundWorkUsesS3AutoSyncWhenNoAccountIsBound() {
        assertEquals(
            true,
            shouldRunAutomaticSync(
                hasBoundAccount = false,
                httpConfigured = false,
                httpAutoSync = false,
                s3Configured = true,
                s3AutoSync = true,
            ),
        )
        assertEquals(
            false,
            shouldRunAutomaticSync(
                hasBoundAccount = false,
                httpConfigured = false,
                httpAutoSync = false,
                s3Configured = true,
                s3AutoSync = false,
            ),
        )
        assertEquals(
            false,
            shouldRunAutomaticSync(
                hasBoundAccount = false,
                httpConfigured = false,
                httpAutoSync = false,
                s3Configured = false,
                s3AutoSync = true,
            ),
        )
        assertEquals(
            false,
            shouldRunAutomaticSync(
                hasBoundAccount = true,
                httpConfigured = false,
                httpAutoSync = false,
                s3Configured = true,
                s3AutoSync = true,
            ),
        )
        assertEquals(
            true,
            shouldRunAutomaticSync(
                hasBoundAccount = true,
                httpConfigured = true,
                httpAutoSync = true,
                s3Configured = true,
                s3AutoSync = false,
            ),
        )
        assertEquals(
            false,
            shouldRunAutomaticSync(
                hasBoundAccount = false,
                httpConfigured = true,
                httpAutoSync = false,
                s3Configured = true,
                s3AutoSync = true,
            ),
        )
        assertEquals(
            false,
            shouldRunAutomaticSync(
                hasBoundAccount = false,
                httpConfigured = false,
                httpAutoSync = false,
                s3Configured = true,
                s3AutoSync = true,
                httpServerConfigured = true,
            ),
        )
        assertEquals(
            true,
            shouldRunAutomaticSync(
                hasBoundAccount = true,
                httpConfigured = true,
                httpAutoSync = true,
                s3Configured = true,
                s3AutoSync = true,
                httpServerConfigured = true,
            ),
        )
    }

    @Test
    fun manualSyncWithoutConfigurationShowsConfigurationHint() {
        val empty = SyncConfiguration(
            httpConfigured = false,
            httpAutoSync = false,
            s3Configured = false,
            s3AutoSync = false,
        )

        assertEquals(
            SyncRequestDecision.ShowConfigurationHint,
            empty.decideSyncRequest(manual = true),
        )
        assertEquals(SyncRequestDecision.Ignore, empty.decideSyncRequest(manual = false))
    }

    @Test
    fun syncReportCombinesCompletedAndFailedSourcesInOriginalOrder() {
        val status = SyncStatusReport()
            .addSummary(httpSyncSummary(pulled = 2, pushed = 3, duplicates = 1, conflicts = 4))
            .addSummary(externalCalendarSyncSummary(subscriptions = 5, events = 6))
            .addFailure("服务器：网络不可用")
            .addFailure("S3：拒绝访问")
            .status()

        assertEquals(
            "同步失败：服务器：网络不可用；S3：拒绝访问；已完成：服务器拉取 2、推送 3；4 个冲突待处理；外部日历 5 个订阅、6 条日程",
            status,
        )
    }

    @Test
    fun syncErrorsFallBackToActionableChineseMessages() {
        assertEquals(
            "同步失败：请检查网络和同步设置",
            syncFailureMessage(Exception()),
        )
        assertEquals(
            "S3 连接失败：请检查网络和设置",
            s3ConnectionFailure(Exception()),
        )
        assertEquals(
            "登录失败：请检查邮箱、密码和服务器",
            authenticationFailureStatus(register = false, Exception()),
        )
    }

    @Test
    fun offlineAccountFailureOffersExplicitDataLossConfirmation() {
        assertEquals(
            "旧账号未同步：旧服务器已停止服务。可确认清除本机旧账号数据后退出。",
            offlineAccountSyncFailure(
                OfflineAccountAction.Logout,
                "旧服务器已停止服务",
            ),
        )
        assertEquals(
            "旧账号未同步：旧服务器已停止服务。可确认清除本机旧账号数据后切换。",
            offlineAccountSyncFailure(
                OfflineAccountAction.Switch,
                "旧服务器已停止服务",
            ),
        )
        assertEquals(
            "旧账号未同步：旧服务器暂时无法连接。可确认清除本机旧账号数据后退出。",
            offlineAccountSyncFailure(OfflineAccountAction.Logout, null),
        )
        assertEquals(
            "旧账号未同步：仍有未同步数据或冲突。可确认清除本机旧账号数据后切换。",
            offlineAccountSyncFailure(
                OfflineAccountAction.Switch,
                "仍有未同步数据或冲突",
            ),
        )
    }

    @Test
    fun backupCountsAndMergeSummaryAreStable() {
        val payload = TaskBackupPayload(
            exportedAt = "2026-11-17T10:00:00Z",
            tasks = listOf(Task(id = "one", title = "任务")),
            categories = emptyList(),
            projects = emptyList(),
            kanbanStatuses = emptyList(),
            projectFolders = emptyList(),
            taskFilters = emptyList(),
        )
        assertEquals(
            BackupPayloadCounts(tasks = 1, categories = 0, projects = 0, kanbanStatuses = 0, filters = 0),
            payload.backupCounts(),
        )
        assertEquals(
            "包含任务 1 条、分类 0 个、清单 0 个、看板状态 0 个、筛选器 0 个。",
            payload.backupCounts().description(),
        )
        assertEquals(
            "已补入 2 条任务、1 个分类、3 个清单、4 个看板状态和 5 个筛选器；跳过 6 条已存在任务。",
            BackupMergeSummary(
                importedTasks = 2,
                categories = 1,
                projects = 3,
                kanbanStatuses = 4,
                filters = 5,
                skippedTasks = 6,
            ).description(),
        )
    }

    @Test
    fun backupFileAndResultMessagesKeepExistingChineseFormat() {
        assertEquals(
            "清辉清单备份-20261117-1034.json",
            backupExportFileName(LocalDateTime.of(2026, 11, 17, 10, 34)),
        )
        assertEquals("备份已导出（2 KB）", backupExportSuccess(2048))
        assertEquals("导出失败：无法写入文件", backupExportFailure(Exception()))
        assertEquals("无法导入：备份文件无效", backupImportFailure(Exception()))
        assertEquals("恢复失败：写入本机数据失败", backupRestoreFailure(Exception()))
    }
}
