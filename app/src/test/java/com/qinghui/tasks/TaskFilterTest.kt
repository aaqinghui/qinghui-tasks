package com.qinghui.tasks

import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskPriority
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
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
    fun completedTasksAreExcludedUnlessRequested() {
        val completed = work.copy(completed = true)

        assertFalse(TaskFilterCriteria().matches(completed, today))
        assertTrue(TaskFilterCriteria(includeCompleted = true).matches(completed, today))
    }
}
