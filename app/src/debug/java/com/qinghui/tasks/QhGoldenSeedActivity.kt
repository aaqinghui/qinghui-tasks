package com.qinghui.tasks

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.os.Bundle
import com.qinghui.tasks.data.SavedTaskFilter
import com.qinghui.tasks.data.TaskDatabase
import com.qinghui.tasks.data.TaskEvents
import com.qinghui.tasks.data.TaskFilterCriteria
import com.qinghui.tasks.data.TaskFilterDateScope
import com.qinghui.tasks.data.TaskTagIds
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
            "agenda" -> "calendar"
            "year" -> "calendar"
            else -> scenario
        }
        val screenTasks = fixtureScreen?.let(fixture::tasksForScreen).orEmpty()
        if (screenTasks.isNotEmpty()) {
            TaskDatabase(context).use { it.upsertAll(screenTasks) }
        }

        val calendar = scenario == "calendar"
        val agenda = scenario == "agenda"
        val year = scenario == "year"
        val matrix = scenario == "matrix"
        val inbox = scenario == "inbox"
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
                    else -> "Tasks"
                },
                selectedDate = date,
                calendarViewMode = when {
                    year -> "Year"
                    agenda -> "ThreeDay"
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
        TaskEvents.notifyChanged(context)
    }

    private companion object {
        const val EXTRA_SCENARIO = "scenario"
    }
}
