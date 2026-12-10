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
import com.qinghui.tasks.interaction.QhControlPolicy
import java.time.LocalDate

/**
 * Pure task projections for the task/upcoming/calendar/matrix pages.
 *
 * This is Android composition, but the rules are shared: limits come from QhControlPolicy and the
 * interaction rules, so Harmony's calendar/task projections produce the same rows. External
 * calendar occurrences only appear on the calendar tab and bypass its metadata filters.
 */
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
    actualTodayDate: LocalDate = LocalDate.now(),
): List<Task> {
    val upcomingEnd = actualTodayDate.plusDays(7)
    // "Upcoming" is exactly the next seven days, matching the drawer label and shared limits.
    val plannedIds = if (targetTab == TaskTab.Today) todayPlanTasks.mapTo(hashSetOf()) { it.id } else emptySet()
    val candidates = when (targetTab) {
        TaskTab.Today -> {
            val scheduled = todayTaskOccurrences(tasks, actualTodayDate)
            if (todayPlanTasks.isEmpty()) scheduled else (todayPlanTasks + scheduled).distinctBy { it.id }
        }
        TaskTab.Upcoming -> tasks.flatMap { task ->
            if (task.supportsRepeatExpansion()) task.repeatOccurrences(actualTodayDate.plusDays(1), upcomingEnd) else listOf(task)
        }
        TaskTab.Calendar -> tasks.flatMap { task ->
            if (task.supportsRepeatExpansion()) calendarRepeatOccurrences(task, calendarRange.first, calendarRange.second) else listOf(task)
        } + externalCalendarTasks
        TaskTab.Inbox, TaskTab.Lists -> tasks.flatMap { criteria.occurrencesFor(it, actualTodayDate) }
        else -> tasks
    }
    val projectById = projects.associateBy { it.id }
    val visible = candidates.asSequence()
        .filter { task ->
            when (targetTab) {
                TaskTab.Inbox -> task.projectId == "inbox"
                TaskTab.Today -> !task.isAbandoned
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
                TaskTab.Lists ->
                    criteria.projectId != "全部" || projectById[task.projectId]?.archived != true
            }
        }
        .filter { task ->
            targetTab !in setOf(TaskTab.Inbox, TaskTab.Lists) || criteria.matchesTaskPage(task, actualTodayDate)
        }
        .filter { it.matchesTaskQuery(query, projectById, kanbanStatuses) }
        .toList()
    val mode = if (targetTab == TaskTab.Inbox || targetTab == TaskTab.Lists) taskSortMode else TaskSortMode.Date
    val project = manualSortProjectId(targetTab, criteria.projectId, fromSavedFilter = false)
    if (mode == TaskSortMode.Manual && project != null && visible.size > 1) {
        val order = tasksInManualOrder(tasks.filter { it.projectId == project })
            .mapIndexed { index, task -> task.id to index }
            .toMap()
        return visible.sortedBy { order[it.repeatSeriesId ?: it.id] ?: Int.MAX_VALUE }
    }
    val comparator = taskListComparator(mode, tasks.associateBy { it.id })
    if (plannedIds.isEmpty()) return visible.sortedWith(comparator)
    // Manually planned tasks stay on top; the sort mode only orders the rest.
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
    val projectsById = projects.associateBy { it.id }
    // Saved filters evaluate their date scope per occurrence, so they expand repeats themselves.
    return tasks.flatMap { task ->
        criteria.occurrencesFor(task, today)
    }
        .filter { it.matchesTaskQuery(query, projectsById, kanbanStatuses) && criteria.matches(it, today) }
        .sortedWith(
            taskListComparator(
                if (criteria.projectId == "全部") TaskSortMode.Date else taskSortMode,
                tasks.associateBy { it.id },
            ),
        )
}

internal fun Task.matchesTaskQuery(
    query: String,
    projectsById: Map<String, TaskProject>,
    statuses: List<TaskKanbanStatus>,
): Boolean {
    if (query.isEmpty()) return true
    fun String.matches() = contains(query, ignoreCase = true)
    // Search fields come from the shared control policy so both platforms search the same fields.
    val tagQuery = if (QhControlPolicy.searchTagHashPrefix && query.startsWith("#")) {
        query.drop(1)
    } else {
        query
    }
    fun String.matchesTag() = tagQuery.isNotEmpty() && contains(tagQuery, ignoreCase = true)
    fun field(name: String) = name in QhControlPolicy.searchViewFields
    return (field("title") && title.matches()) ||
        (field("note") && note.matches()) ||
        (field("url") && url.matches()) ||
        (field("checklist") && checklistItems.any { it.title.matches() }) ||
        (field("tag") && projectsById[projectId]?.tags?.any { it.id in tagIds && it.name.matchesTag() } == true) ||
        (field("status") && kanbanStatusLabel(kanbanStatus, statuses, projectId).matches())
}
