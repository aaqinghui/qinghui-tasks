package com.qinghui.tasks

import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskFilterCriteria
import com.qinghui.tasks.data.TaskFilterDateScope
import com.qinghui.tasks.data.TaskPriority
import com.qinghui.tasks.data.SavedTaskFilter
import com.qinghui.tasks.data.TaskBackup
import com.qinghui.tasks.data.mergeSavedFilters
import com.qinghui.tasks.data.occurrencesFor
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.LocalDate

class TaskFilterTest {
    private val today = LocalDate.of(2026, 11, 15)

    private val work = Task(
        id = "work",
        title = "提交周报",
        dueDate = "2026-11-15",
        categoryId = "work",
        projectId = "project-a",
        tagIdsJson = """["tag-a"]""",
        priority = TaskPriority.HIGH,
    )

    @Test
    fun systemFiltersIncludeEveryShortcutAndUseStableKeysAcrossCategoryRenames() {
        val categories = com.qinghui.tasks.data.TaskCategory.defaultCategories
        val views = systemTaskFilters(categories)
        assertEquals(setOf("收集箱", "所有任务", "今天", "未来 7 天", "已完成", "工作", "学习", "生活"), views.map { it.title }.toSet())
        assertEquals(views.size, views.distinctBy { it.key }.size)
        val renamed = categories.map { it.copy(name = "新的" + it.name) }
        assertEquals(views.map { it.key }, systemTaskFilters(renamed).map { it.key })
        assertFalse(views.any { it.key == customTaskFilterKey("system:today") })
    }

    @Test
    fun criteriaRequireEveryConfiguredCondition() {
        val criteria = TaskFilterCriteria(
            projectId = "project-a",
            categoryId = "work",
            tagId = "tag-a",
            priority = "high",
            dateScope = TaskFilterDateScope.Today,
        )

        assertTrue(criteria.matches(work, today))
        assertFalse(criteria.copy(priority = "low").matches(work, today))
        assertFalse(criteria.copy(tagId = "tag-b").matches(work, today))
    }

    @Test
    fun dateScopesCoverOverdueAndNextSevenDays() {
        val overdue = work.copy(dueDate = "2026-11-14")
        val future = work.copy(dueDate = "2026-11-20")
        val undated = work.copy(dueDate = "")

        assertTrue(TaskFilterCriteria(dateScope = TaskFilterDateScope.Overdue).matches(overdue, today))
        assertTrue(TaskFilterCriteria(dateScope = TaskFilterDateScope.Next7Days).matches(future, today))
        assertTrue(TaskFilterCriteria(dateScope = TaskFilterDateScope.NoDate).matches(undated, today))
        assertFalse(TaskFilterCriteria(dateScope = TaskFilterDateScope.Today).matches(overdue, today))
    }

    @Test
    fun dateScopesRespectMultiDayCoverageAndEndDate() {
        val spanning = work.copy(dueDate = "2026-11-14", endDate = "2026-11-16")

        assertTrue(TaskFilterCriteria(dateScope = TaskFilterDateScope.Today).matches(spanning, today))
        assertFalse(TaskFilterCriteria(dateScope = TaskFilterDateScope.Overdue).matches(spanning, today))
    }

    @Test
    fun savedFilterDateScopesExpandRepeatOccurrences() {
        val daily = Task(
            id = "daily-filter",
            title = "每日任务",
            dueDate = "2026-11-10",
            repeatJson = """{"enabled":true,"type":"daily","interval":1}""",
            categoryId = "work",
        )
        val criteria = TaskFilterCriteria(categoryId = "work", dateScope = TaskFilterDateScope.Today)
        val occurrences = criteria.occurrencesFor(daily, today)

        assertTrue(occurrences.any { it.repeatInstanceDate == "2026-11-15" })
        assertTrue(occurrences.any { criteria.matches(it, today) })
    }

    @Test
    fun pageFilterExpandsRepeatOccurrencesForOverdueScope() {
        val daily = Task(
            id = "daily-page",
            title = "每日任务",
            dueDate = "2026-11-10",
            repeatJson = """{"enabled":true,"type":"daily","interval":1}""",
            projectId = "inbox",
        )
        val visible = visibleTasksForPage(
            targetTab = TaskTab.Lists,
            tasks = listOf(daily),
            projects = emptyList(),
            kanbanStatuses = emptyList(),
            criteria = TaskFilterCriteria(dateScope = TaskFilterDateScope.Overdue),
            query = "",
            taskSortMode = TaskSortMode.Date,
            calendarRange = today to today,
            calendarCategoryIds = emptySet(),
            calendarProjectId = "全部",
            calendarTagId = "全部",
            externalCalendarTasks = emptyList(),
            actualTodayDate = today,
        )

        assertTrue(visible.any { it.repeatInstanceDate == "2026-11-14" })
        assertTrue(visible.all { it.scheduleDate < today.toString() })
    }

    @Test
    fun completedTasksAreExcludedUnlessRequested() {
        val completed = work.copy(completed = true)

        assertFalse(TaskFilterCriteria().matches(completed, today))
        assertTrue(TaskFilterCriteria(includeCompleted = true).matches(completed, today))
    }

    @Test
    fun mainPageKeepsCompletedAndAbandonedTasksForSectionsAndBoardColumns() {
        val completed = work.copy(id = "completed", projectId = "inbox", completed = true)
        val abandoned = work.copy(id = "abandoned", projectId = "inbox", kanbanStatus = "abandoned")

        assertTrue(TaskFilterCriteria().matchesTaskPage(completed, today))
        assertTrue(TaskFilterCriteria().matchesTaskPage(abandoned, today))
        assertFalse(TaskFilterCriteria().matches(abandoned, today))

        val visible = visibleTasksForPage(
            targetTab = TaskTab.Inbox,
            tasks = listOf(completed, abandoned),
            projects = emptyList(),
            kanbanStatuses = emptyList(),
            criteria = TaskFilterCriteria(),
            query = "",
            taskSortMode = TaskSortMode.Date,
            calendarRange = today to today,
            calendarCategoryIds = emptySet(),
            calendarProjectId = "全部",
            calendarTagId = "全部",
            externalCalendarTasks = emptyList(),
            actualTodayDate = today,
        )

        assertEquals(setOf("completed", "abandoned"), visible.map { it.id }.toSet())
    }

    @Test
    fun manualSortKeepsExpandedRepeatOccurrences() {
        val daily = Task(
            id = "daily-manual",
            title = "每日任务",
            dueDate = "2026-11-10",
            repeatJson = """{"enabled":true,"type":"daily","interval":1}""",
            projectId = "project-a",
            sortOrder = 10L,
        )
        val other = Task(
            id = "other-manual",
            title = "另一项",
            dueDate = "2026-11-14",
            projectId = "project-a",
            sortOrder = 20L,
        )

        val visible = visibleTasksForPage(
            targetTab = TaskTab.Lists,
            tasks = listOf(daily, other),
            projects = emptyList(),
            kanbanStatuses = emptyList(),
            criteria = TaskFilterCriteria(
                projectId = "project-a",
                dateScope = TaskFilterDateScope.Overdue,
            ),
            query = "",
            taskSortMode = TaskSortMode.Manual,
            calendarRange = today to today,
            calendarCategoryIds = emptySet(),
            calendarProjectId = "全部",
            calendarTagId = "全部",
            externalCalendarTasks = emptyList(),
            actualTodayDate = today,
        )

        assertEquals(6, visible.size)
        assertTrue(visible.any { it.repeatInstanceDate == "2026-11-14" })
        assertTrue(visible.any { it.id == "other-manual" })
    }

    @Test
    fun pageSearchStripsHashPrefixForTagNames() {
        val tag = com.qinghui.tasks.data.ProjectTag(id = "tag-work", name = "工作")
        val project = com.qinghui.tasks.data.TaskProject(
            id = "project-a",
            name = "清单",
            color = "#5479D4",
            tags = listOf(tag),
        )
        val tagged = work.copy(tagIdsJson = """["tag-work"]""")

        assertTrue(tagged.matchesTaskQuery("#工作", mapOf(project.id to project), emptyList()))
        assertTrue(tagged.matchesTaskQuery("工作", mapOf(project.id to project), emptyList()))
        assertFalse(tagged.matchesTaskQuery("#生活", mapOf(project.id to project), emptyList()))
    }

    @Test
    fun mergeKeepsTheNewestFilterVersionIncludingTombstone() {
        val old = SavedTaskFilter(id = "filter", name = "旧名字", updatedAt = 100, version = 1)
        val new = old.copy(name = "新名字", updatedAt = 200, version = 2)
        val deleted = new.copy(updatedAt = 300, version = 3, deleted = true)

        assertEquals(listOf(new), mergeSavedFilters(listOf(old), listOf(new)))
        assertEquals(listOf(deleted), mergeSavedFilters(listOf(new), listOf(deleted)))
    }

    @Test
    fun filtersRoundTripThroughBackupPayload() {
        val filter = SavedTaskFilter(
            id = "filter-backup",
            name = "本周工作",
            criteria = TaskFilterCriteria(categoryId = "work", dateScope = TaskFilterDateScope.Next7Days),
            updatedAt = 1234,
            version = 3,
        )
        val bytes = TaskBackup.encode(
            tasks = emptyList(),
            categories = emptyList(),
            projects = emptyList(),
            kanbanStatuses = emptyList(),
            projectFolders = emptyList(),
            taskFilters = listOf(filter),
        )
        val decoded = TaskBackup.decode(bytes)

        assertEquals(listOf(filter), decoded.taskFilters)
    }
}
