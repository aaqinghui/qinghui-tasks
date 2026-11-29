package com.qinghui.tasks

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.os.Bundle
import com.qinghui.tasks.data.SavedTaskFilter
import com.qinghui.tasks.data.ExternalCalendarInfo
import com.qinghui.tasks.data.ExternalCalendarStore
import com.qinghui.tasks.data.ExternalCalendarSubscription
import com.qinghui.tasks.data.ExternalEventOccurrence
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskDatabase
import com.qinghui.tasks.data.TaskEvents
import com.qinghui.tasks.data.TaskFilterCriteria
import com.qinghui.tasks.data.TaskFilterDateScope
import com.qinghui.tasks.data.TaskTagIds
import com.qinghui.tasks.data.TaskPriority
import com.qinghui.tasks.sync.HttpSettingsStore
import com.qinghui.tasks.sync.S3SettingsStore
import com.qinghui.tasks.sync.SiyuanSettingsStore
import com.qinghui.tasks.sync.TaskCategoryStore
import com.qinghui.tasks.sync.TaskProjectStore
import java.time.LocalDate

class QhGoldenSeedActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val scenario = intent.getStringExtra(EXTRA_SCENARIO).orEmpty().ifBlank { "today" }
        val baseDate = LocalDate.now()
        val fixture = QhParityFixture.load(applicationContext, baseDate)
        seed(applicationContext, scenario, baseDate, fixture)
        val target = Intent(this, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
            if (scenario == "editor") {
                putExtra(
                    MainActivity.EXTRA_OPEN_TASK_ID,
                    requireNotNull(fixture.firstTaskIdForScreen("editor")) {
                        "fixture screen 'editor' must contain a task"
                    },
                )
            }
        }
        startActivity(target)
        finish()
    }

    private fun seed(
        context: Context,
        scenario: String,
        baseDate: LocalDate,
        fixture: QhParityFixture,
    ) {
        val date = baseDate.toString()
        context.deleteDatabase("qinghui_tasks.db")
        TaskCategoryStore(context).save(fixture.categories)
        TaskProjectStore(context).save(fixture.projects)
        TaskFilterStore(context).save(
            listOf(
                SavedTaskFilter(
                    id = "filter_week",
                    name = "本周重点",
                    criteria = TaskFilterCriteria(dateScope = TaskFilterDateScope.Next7Days),
                ),
            ),
        )

        val fixtureScreen = when (scenario) {
            "empty" -> null
            "week-many" -> null
            "agenda" -> "calendar"
            "year" -> "calendar"
            "reference-external" -> "calendar"
            "reference-sync-empty",
            "reference-sync-filled",
            "reference-sync-error",
            "reference-conflict",
            "reference-manage",
            "reference-filter",
            "reference-completed",
            "reference-settings",
            -> "today"
            else -> scenario
        }
        val screenTasks = fixtureScreen?.let(fixture::tasksForScreen).orEmpty()
        if (screenTasks.isNotEmpty()) {
            TaskDatabase(context).use { it.upsertAll(screenTasks) }
        }
        if (scenario == "week-many") {
            TaskDatabase(context).use { database ->
                database.upsertAll(
                    listOf(
                        Task(
                            id = "week-many-design",
                            title = "设计评审",
                            dueDate = date,
                            dueTime = "09:00",
                            endTime = "10:00",
                            priority = TaskPriority.HIGH,
                        ),
                        Task(
                            id = "week-many-standup",
                            title = "项目周会",
                            dueDate = date,
                            dueTime = "09:30",
                            endTime = "10:30",
                            priority = TaskPriority.MEDIUM,
                        ),
                        Task(
                            id = "week-many-weekly",
                            title = "整理本周项目计划",
                            dueDate = date,
                            dueTime = "14:00",
                            priority = TaskPriority.LOW,
                        ),
                        Task(
                            id = "week-many-review",
                            title = "晚间复盘",
                            dueDate = date,
                            dueTime = "18:00",
                        ),
                        Task(
                            id = "week-many-extra",
                            title = "临时插入任务",
                            dueDate = date,
                            dueTime = "19:00",
                        ),
                    ),
                )
            }
        }
        if (scenario == "reference-conflict") {
            val source = screenTasks.first()
            TaskDatabase(context).use { database ->
                database.upsertAll(
                    listOf(
                        source.copy(
                            id = "fixture_conflict",
                            title = "同步冲突：${source.title}",
                            httpConflictRemoteJson = org.json.JSONObject()
                                .put("title", "服务器版本：${source.title}")
                                .put("note", "远端已修改标题和备注")
                                .toString(),
                        ),
                    ),
                )
            }
        }

        val calendar = scenario == "calendar"
        val agenda = scenario == "agenda"
        val year = scenario == "year"
        val matrix = scenario == "matrix"
        val inbox = scenario == "inbox"
        val externalReference = scenario == "reference-external"
        val inboxSeedTask = if (inbox) {
            fixture.tasksForScreen("inbox").firstOrNull()
        } else {
            null
        }
        TaskUiStateStore(context).save(
            TaskUiState(
                tab = if (inbox) "Inbox" else "Today",
                section = when {
                    calendar -> "Calendar"
                    agenda -> "Calendar"
                    year -> "Calendar"
                    matrix -> "Matrix"
                    externalReference -> "Calendar"
                    else -> "Tasks"
                },
                selectedDate = date,
                calendarViewMode = when {
                    year -> "Year"
                    agenda -> "ThreeDay"
                    externalReference -> "List"
                    else -> "Month"
                },
                calendarMonthStyle = "Schedule",
                calendarWeekGrid = true,
                taskSortMode = "Date",
                selectedCategory = inboxSeedTask?.categoryId ?: "全部",
                selectedTagId = inboxSeedTask
                    ?.let { TaskTagIds.decode(it.tagIdsJson).firstOrNull() }
                    ?: "全部",
                selectedProjectId = "全部",
                selectedFolderId = "全部",
                calendarCategoryFilter = fixture.categories.joinToString(",") { it.id },
                calendarProjectId = "全部",
                calendarTagId = "全部",
            ),
        )
        seedReferenceSettings(context, scenario, date)
        TaskEvents.notifyChanged(context)
    }

    private fun seedReferenceSettings(context: Context, scenario: String, date: String) {
        when (scenario) {
            "reference-sync-filled" -> {
                HttpSettingsStore(context).saveSession(
                    baseUrl = "https://sync.example.com",
                    token = "fixture-session-token",
                    email = "fixture@qinghui.example",
                    displayName = "参考账号",
                    workspaceId = "workspace-reference",
                    workspaceName = "参考工作区",
                    expiresAt = "",
                )
                HttpSettingsStore(context).setAutoSyncEnabled(false)
                SiyuanSettingsStore(context).save("https://notes.example.com", "fixture-siyuan-token")
                S3SettingsStore(context).save(
                    endpoint = "https://s3.example.com",
                    bucket = "qinghui-reference",
                    objectKey = "qinghui/tasks.json",
                    region = "us-east-1",
                    accessKeyId = "AKIAFIXTURE",
                    secretAccessKey = "fixture-secret",
                )
            }
            "reference-sync-error" -> {
                SiyuanSettingsStore(context).recordSyncStatus("登录失败：服务器地址不可达，请检查网络")
            }
            "reference-external" -> {
                HttpSettingsStore(context).saveSession(
                    baseUrl = "https://sync.example.com",
                    token = "fixture-session-token",
                    email = "fixture@qinghui.example",
                    displayName = "参考账号",
                    workspaceId = "workspace-reference",
                    workspaceName = "参考工作区",
                    expiresAt = "",
                )
                HttpSettingsStore(context).setAutoSyncEnabled(false)
                seedExternalCalendar(context, date)
            }
        }
    }

    private fun seedExternalCalendar(context: Context, date: String) {
        val store = ExternalCalendarStore(context)
        try {
            store.clearAll()
            store.replaceSubscriptions(
                listOf(
                    ExternalCalendarSubscription(
                        id = "fixture_external",
                        kind = "ics",
                        name = "产品团队日历",
                        url = "https://calendar.example.com/team.ics",
                        username = "",
                        color = "#5479D4",
                        enabled = true,
                        status = "ok",
                        lastError = "",
                        lastSyncedAt = "${date}T08:00:00+08:00",
                        calendars = listOf(
                            ExternalCalendarInfo(
                                id = "team",
                                name = "产品团队",
                                description = "产品评审与发布节奏",
                                color = "#5479D4",
                                enabled = true,
                                readOnly = true,
                            ),
                        ),
                    ),
                ),
            )
            store.replaceEvents(
                listOf(
                    ExternalEventOccurrence(
                        id = "fixture_external_event",
                        subscriptionId = "fixture_external",
                        calendarId = "team",
                        calendarName = "产品团队",
                        calendarColor = "#5479D4",
                        uid = "fixture-event-uid",
                        recurrenceId = "",
                        title = "产品评审会",
                        description = "评审第十一波参考金标与 Harmony 对照范围。",
                        location = "3F 会议室",
                        startDate = date,
                        endDate = date,
                        startTime = "10:00",
                        endTime = "11:00",
                        allDay = false,
                        timezone = "Asia/Shanghai",
                        status = "CONFIRMED",
                        url = "https://calendar.example.com/team.ics",
                        sourceName = "产品团队日历",
                        recurring = false,
                    ),
                ),
            )
        } finally {
            store.close()
        }
    }

    private companion object {
        const val EXTRA_SCENARIO = "scenario"
    }
}
