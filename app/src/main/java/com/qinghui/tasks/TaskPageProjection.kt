package com.qinghui.tasks

import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskFilterCriteria
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.isExternalCalendarTask
import com.qinghui.tasks.data.matches
import com.qinghui.tasks.data.occurrencesFor
import com.qinghui.tasks.data.repeatOccurrences
import com.qinghui.tasks.data.supportsRepeatExpansion
import com.qinghui.tasks.data.tasksInManualOrder
import java.time.LocalDate

internal fun visibleTasksForPage(
    targetTab: TaskTab,
    tasks: List<Task>,
    projects: List<TaskProject>,
    kanbanStatuses: List<TaskKanbanStatus>,
    criteria: TaskFilterCriteria,
    query: String,
    taskSortMode: TaskSortMode,
    calendarRange: Pair<LocalDate, LocalDate>,
    calendarCategoryIds: Set<String>,
    calendarProjectId: String,
    calendarTagId: String,
    externalCalendarTasks: List<Task>,
    todayPlanTasks: List<Task> = emptyList(),
): List<Task> {
    val today = Task.today()
    val actualTodayDate = LocalDate.parse(today)
    val upcomingEnd = actualTodayDate.plusDays(7)
    val plannedIds = if (targetTab == TaskTab.Today) todayPlanTasks.mapTo(hashSetOf()) { it.id } else emptySet()
    val candidates = when (targetTab) {
        TaskTab.Today -> (todayPlanTasks + todayTaskOccurrences(tasks, actualTodayDate)).distinctBy { it.id }
        TaskTab.Upcoming -> tasks.flatMap { task ->
            if (task.supportsRepeatExpansion()) task.repeatOccurrences(actualTodayDate.plusDays(1), upcomingEnd) else listOf(task)
        }
        TaskTab.Calendar -> tasks.flatMap { task ->
            if (task.supportsRepeatExpansion()) calendarRepeatOccurrences(task, calendarRange.first, calendarRange.second) else listOf(task)
        } + externalCalendarTasks
        else -> tasks
    }
    val projectById = projects.associateBy { it.id }
    val visible = candidates.asSequence()
        .filter { task ->
            when (targetTab) {
                TaskTab.Inbox -> task.projectId == "inbox" &&
                    (criteria.categoryId == "全部" || task.categoryId == criteria.categoryId) &&
                    (criteria.tagId == "全部" || criteria.tagId in task.tagIds)
                TaskTab.Today -> !task.isAbandoned &&
                    (task.id in plannedIds || calendarTaskCoversDate(task, actualTodayDate))
                TaskTab.Upcoming -> !task.isAbandoned &&
                    calendarTaskOverlaps(task, actualTodayDate.plusDays(1), upcomingEnd)
                TaskTab.Calendar -> {
                    val categoryMatches = isExternalCalendarTask(task) ||
                        calendarCategoryIds.isEmpty() || task.categoryId in calendarCategoryIds
                    val projectMatches = isExternalCalendarTask(task) ||
                        calendarProjectId == "全部" || task.projectId == calendarProjectId
                    val tagMatches = isExternalCalendarTask(task) ||
                        calendarTagId == "全部" || calendarTagId in task.tagIds
                    !task.isAbandoned && categoryMatches && projectMatches && tagMatches &&
                        calendarTaskOverlaps(task, calendarRange.first, calendarRange.second)
                }
                TaskTab.Matrix -> {
                    val categoryMatches = calendarCategoryIds.isEmpty() || task.categoryId in calendarCategoryIds
                    val projectMatches = calendarProjectId == "全部" || task.projectId == calendarProjectId
                    val tagMatches = calendarTagId == "全部" || calendarTagId in task.tagIds
                    !task.completed && !task.isAbandoned && categoryMatches && projectMatches && tagMatches
                }
                TaskTab.Lists -> {
                    val projectActive = criteria.projectId != "全部" || projectById[task.projectId]?.archived != true
                    projectActive &&
                        (criteria.projectId == "全部" || task.projectId == criteria.projectId) &&
                        (criteria.categoryId == "全部" || task.categoryId == criteria.categoryId) &&
                        (criteria.tagId == "全部" || criteria.tagId in task.tagIds)
                }
            }
        }
        .filter { task ->
            targetTab !in setOf(TaskTab.Inbox, TaskTab.Lists) ||
                (
                    (criteria.priority == "全部" || task.priority.wireValue == criteria.priority) &&
                        criteria.dateScope.matches(task, actualTodayDate)
                    )
        }
        .filter {
            query.isBlank() || it.title.contains(query, true) || it.note.contains(query, true) || it.url.contains(query, true) ||
                it.checklistItems.any { checklistItem -> checklistItem.title.contains(query, true) } ||
                it.tagIds.any { tagId -> projectById[it.projectId]?.tags?.firstOrNull { tag -> tag.id == tagId }?.name?.contains(query, true) == true } ||
                kanbanStatusLabel(it.kanbanStatus, kanbanStatuses, it.projectId).contains(query, true)
        }
        .toList()
    val mode = if (targetTab == TaskTab.Inbox || targetTab == TaskTab.Lists) taskSortMode else TaskSortMode.Date
    val project = manualSortProjectId(targetTab, criteria.projectId, fromSavedFilter = false)
    if (mode == TaskSortMode.Manual && project != null && visible.size > 1) {
        val visibleIds = visible.mapTo(hashSetOf()) { it.id }
        return tasksInManualOrder(candidates.filter { it.projectId == project }).filter { it.id in visibleIds }
    }
    val comparator = taskListComparator(mode, tasks.associateBy { it.id })
    if (plannedIds.isEmpty()) return visible.sortedWith(comparator)
    val (planned, scheduled) = visible.partition { it.id in plannedIds }
    return planned + scheduled.sortedWith(comparator)
}

internal fun visibleTasksForSavedFilter(
    tasks: List<Task>,
    projects: List<TaskProject>,
    kanbanStatuses: List<TaskKanbanStatus>,
    criteria: TaskFilterCriteria,
    query: String,
    taskSortMode: TaskSortMode,
): List<Task> {
    val today = LocalDate.now()
    return tasks.flatMap { task ->
        criteria.occurrencesFor(task, today)
    }
        .filter { task ->
            criteria.matches(task, today) &&
                (
                    query.isBlank() ||
                        task.title.contains(query, true) ||
                        task.note.contains(query, true) ||
                        task.url.contains(query, true) ||
                        task.checklistItems.any { it.title.contains(query, true) } ||
                        task.tagIds.any { tagId ->
                            projects.firstOrNull { it.id == task.projectId }
                                ?.tags
                                ?.firstOrNull { it.id == tagId }
                                ?.name
                                ?.contains(query, true) == true
                        } ||
                        kanbanStatusLabel(task.kanbanStatus, kanbanStatuses, task.projectId)
                            .contains(query, true)
                    )
        }
        .sortedWith(
            taskListComparator(
                if (criteria.projectId == "全部") TaskSortMode.Date else taskSortMode,
                tasks.associateBy { it.id },
            ),
        )
}
