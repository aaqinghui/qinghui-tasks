package com.qinghui.tasks

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.os.Bundle
import com.qinghui.tasks.data.ProjectTag
import com.qinghui.tasks.data.SavedTaskFilter
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskChecklistItem
import com.qinghui.tasks.data.TaskChecklistItems
import com.qinghui.tasks.data.TaskDatabase
import com.qinghui.tasks.data.TaskEvents
import com.qinghui.tasks.data.TaskFilterCriteria
import com.qinghui.tasks.data.TaskFilterDateScope
import com.qinghui.tasks.data.TaskPriority
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.TaskTagIds
import com.qinghui.tasks.sync.TaskCategoryStore
import com.qinghui.tasks.sync.TaskProjectStore
import java.time.LocalDate

class QhGoldenSeedActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val scenario = intent.getStringExtra(EXTRA_SCENARIO).orEmpty().ifBlank { "today" }
        seed(applicationContext, scenario)
        val target = Intent(this, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
            when (scenario) {
                "editor" -> putExtra(MainActivity.EXTRA_OPEN_TASK_ID, TASK_REPEAT)
            }
        }
        startActivity(target)
        finish()
    }

    private fun seed(context: Context, scenario: String) {
        val today = LocalDate.now()
        val date = today.toString()
        context.deleteDatabase("qinghui_tasks.db")
        TaskCategoryStore(context).save(CATEGORIES)
        TaskProjectStore(context).save(PROJECTS)
        TaskFilterStore(context).save(
            listOf(
                SavedTaskFilter(
                    id = "filter_week",
                    name = "本周重点",
                    criteria = TaskFilterCriteria(dateScope = TaskFilterDateScope.Next7Days),
                ),
            ),
        )
        if (scenario != "empty") {
            TaskDatabase(context).use { it.upsertAll(goldenTasks(date, today)) }
        }
        val calendar = scenario == "calendar"
        val agenda = scenario == "agenda"
        val matrix = scenario == "matrix"
        val inbox = scenario == "inbox"
        TaskUiStateStore(context).save(
            TaskUiState(
                tab = if (inbox) "Inbox" else "Today",
                section = when {
                    calendar -> "Calendar"
                    agenda -> "Calendar"
                    matrix -> "Matrix"
                    else -> "Tasks"
                },
                selectedDate = date,
                calendarViewMode = if (agenda) "ThreeDay" else "Month",
                calendarMonthStyle = "Schedule",
                calendarWeekGrid = true,
                taskSortMode = "Date",
                selectedCategory = if (inbox) "work" else "全部",
                selectedTagId = if (inbox) TAG_WEEK else "全部",
                selectedProjectId = "全部",
                selectedFolderId = "全部",
                calendarCategoryFilter = "work,study,life",
                calendarProjectId = "全部",
                calendarTagId = "全部",
            ),
        )
        TaskEvents.notifyChanged(context)
    }

    private fun goldenTasks(date: String, today: LocalDate): List<Task> {
        val yesterday = today.minusDays(1).toString()
        val tomorrow = today.plusDays(1).toString()
        val later = today.plusDays(14).toString()
        val checklist = TaskChecklistItems.encode(
            listOf(
                TaskChecklistItem("golden-check-1", "列出页面与接口", completed = true),
                TaskChecklistItem("golden-check-2", "补充设备截图", completed = false),
                TaskChecklistItem("golden-check-3", "同步鸿蒙参考端", completed = false),
            ),
        )
        val repeat = """{"enabled":true,"type":"weekly","interval":1,"weekDays":[2],"endType":"never"}"""
        return listOf(
            Task(
                id = TASK_OVERDUE,
                title = "提交上季度报销",
                note = "财务收集截止到昨天",
                dueDate = yesterday,
                priority = TaskPriority.HIGH,
                categoryId = "finance",
                projectId = "inbox",
                tagIdsJson = TaskTagIds.encode(listOf(TAG_WEEK)),
            ),
            Task(
                id = TASK_TODAY,
                title = "整理本周项目计划",
                note = "把本周要交付的页面和接口列清楚。",
                checklistItemsJson = checklist,
                url = "https://example.com/qh",
                dueDate = date,
                dueTime = "18:00",
                priority = TaskPriority.MEDIUM,
                categoryId = "work",
                projectId = PROJECT_RELEASE,
                tagIdsJson = TaskTagIds.encode(listOf(TAG_WEEK, TAG_DESIGN)),
            ),
            Task(
                id = TASK_HARMONY,
                title = "补充鸿蒙组件验收",
                note = "等预览确认后再合并。",
                dueDate = date,
                dueTime = "15:00",
                priority = TaskPriority.MEDIUM,
                categoryId = "study",
                projectId = "inbox",
                tagIdsJson = TaskTagIds.encode(listOf(TAG_REVIEW)),
            ),
            Task(
                id = TASK_COMPLETED,
                title = "预约牙科复诊",
                note = "已完成",
                dueDate = date,
                dueTime = "11:00",
                categoryId = "life",
                projectId = "inbox",
                completed = true,
            ),
            Task(
                id = TASK_INBOX,
                title = "归档本周会议记录",
                note = "按分类和标签快速清理",
                categoryId = "work",
                projectId = "inbox",
                tagIdsJson = TaskTagIds.encode(listOf(TAG_WEEK)),
            ),
            Task(
                id = TASK_MATRIX_URGENT_IMPORTANT,
                title = "上线前回归检查",
                note = "明天完成主路径",
                dueDate = tomorrow,
                priority = TaskPriority.HIGH,
                categoryId = "work",
                projectId = PROJECT_RELEASE,
            ),
            Task(
                id = TASK_MATRIX_IMPORTANT,
                title = "规划下季度路线并整理跨端组件验收计划",
                note = "下两周安排",
                dueDate = later,
                priority = TaskPriority.MEDIUM,
                categoryId = "study",
                projectId = PROJECT_RELEASE,
            ),
            Task(
                id = TASK_MATRIX_URGENT,
                title = "回复合作方邮件",
                note = "两天内确认",
                dueDate = today.plusDays(2).toString(),
                priority = TaskPriority.LOW,
                categoryId = "work",
                projectId = "inbox",
            ),
            Task(
                id = TASK_MATRIX_NORMAL,
                title = "整理阅读清单",
                note = "没有明确期限",
                priority = TaskPriority.NONE,
                categoryId = "life",
                projectId = "inbox",
            ),
            Task(
                id = TASK_REPEAT,
                title = "每周复盘项目进度",
                note = "记录本周完成、风险和下周计划。",
                checklistItemsJson = checklist,
                dueDate = tomorrow,
                dueTime = "20:00",
                repeatJson = repeat,
                priority = TaskPriority.MEDIUM,
                categoryId = "study",
                projectId = PROJECT_RELEASE,
                tagIdsJson = TaskTagIds.encode(listOf(TAG_REVIEW)),
            ),
        )
    }

    private companion object {
        const val EXTRA_SCENARIO = "scenario"
        const val TAG_WEEK = "tag_week"
        const val TAG_REVIEW = "tag_review"
        const val TAG_DESIGN = "tag_design"
        const val PROJECT_RELEASE = "project_release"
        const val TASK_OVERDUE = "golden_overdue"
        const val TASK_TODAY = "golden_today"
        const val TASK_HARMONY = "golden_harmony"
        const val TASK_COMPLETED = "golden_completed"
        const val TASK_INBOX = "golden_inbox"
        const val TASK_MATRIX_URGENT_IMPORTANT = "golden_matrix_urgent_important"
        const val TASK_MATRIX_IMPORTANT = "golden_matrix_important"
        const val TASK_MATRIX_URGENT = "golden_matrix_urgent"
        const val TASK_MATRIX_NORMAL = "golden_matrix_normal"
        const val TASK_REPEAT = "golden_repeat"

        val CATEGORIES = listOf(
            TaskCategory("work", "工作", "#E26966", "🎯"),
            TaskCategory("study", "学习", "#4D6EF5", "📖"),
            TaskCategory("life", "生活", "#4FAF91", "☘️"),
            TaskCategory("finance", "财务", "#E0A23E", "💰"),
        )
        val PROJECTS = listOf(
            TaskProject(
                "inbox",
                "收集箱",
                "#4D6EF5",
                tags = listOf(
                    ProjectTag(TAG_WEEK, "本周", "#4D6EF5"),
                    ProjectTag(TAG_REVIEW, "复盘", "#4FAF91"),
                ),
            ),
            TaskProject(
                PROJECT_RELEASE,
                "产品发布",
                "#E26966",
                sort = 1,
                tags = listOf(
                    ProjectTag(TAG_WEEK, "本周", "#4D6EF5"),
                    ProjectTag(TAG_DESIGN, "设计", "#7B6DD8"),
                    ProjectTag(TAG_REVIEW, "复盘", "#4FAF91"),
                ),
            ),
        )
    }
}
