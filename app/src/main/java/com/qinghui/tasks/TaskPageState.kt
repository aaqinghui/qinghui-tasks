package com.qinghui.tasks

import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskProject
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.text.Collator
import java.util.Locale

// "inbox" is the built-in id; its display name is localized here instead of being stored.
internal fun projectDisplayName(project: TaskProject): String =
    if (project.id == "inbox") "收集箱" else project.name

internal fun taskPageTitle(
    tab: TaskTab,
    selectedProjectId: String,
    projects: List<TaskProject>,
    categoryName: String? = null,
): String = when {
    tab == TaskTab.Today -> "今天"
    tab == TaskTab.Lists && selectedProjectId != "全部" ->
        projects.firstOrNull { it.id == selectedProjectId }?.let(::projectDisplayName) ?: "清单"
    tab == TaskTab.Lists -> categoryName ?: "所有任务"
    else -> tab.title
}

internal fun manualSortProjectId(tab: TaskTab, selectedProjectId: String, fromSavedFilter: Boolean): String? =
    if (fromSavedFilter) null else when (tab) {
        TaskTab.Inbox -> "inbox"
        TaskTab.Lists -> selectedProjectId.takeUnless { it == "全部" }
        else -> null
    }

/**
 * Shared task ordering: completed sink, pinned rows (including a repeat series' pinned root) first,
 * then the selected mode, then a stable id/parent/date tiebreak. Repeat roots decide date order so
 * an occurrence sorts next to its series, not by its own expanded date.
 */
internal fun taskListComparator(mode: TaskSortMode, taskById: Map<String, Task>): Comparator<Task> {
    fun root(task: Task): Task = task.parentId?.let { taskById[it] } ?: task
    fun isPinned(task: Task): Boolean =
        task.pinned || task.repeatSeriesId?.let { taskById[it]?.pinned } == true

    val dateOrder = compareBy<Task> { root(it).scheduleDate.ifBlank { "9999-12-31" } }
        .thenBy { root(it).scheduleTime }
    val selectedOrder = when (mode) {
        TaskSortMode.Date, TaskSortMode.Manual -> dateOrder
        TaskSortMode.Priority -> compareByDescending<Task> { root(it).priority.ordinal }.thenComparing(dateOrder)
        TaskSortMode.Created -> compareByDescending<Task> { root(it).createdAt }.thenComparing(dateOrder)
        TaskSortMode.Title -> compareBy<Task, String>(Collator.getInstance(Locale.CHINA)) { root(it).title }.thenComparing(dateOrder)
    }
    return compareBy<Task> { it.completed }
        .then(compareByDescending<Task> { isPinned(it) })
        .thenComparing(selectedOrder)
        .thenBy { root(it).id }
        .thenBy { if (it.parentId.isNullOrBlank()) 0 else 1 }
        .thenBy { it.scheduleDate.ifBlank { "9999-12-31" } }
        .thenBy { it.scheduleTime }
}

internal fun todayDisplay(date: String): String = runCatching {
    LocalDate.parse(date).format(DateTimeFormatter.ofPattern("M月d日 EEEE", Locale.CHINA))
}.getOrDefault("")

private fun dueText(task: Task, referenceDate: String): String {
    val date = runCatching { LocalDate.parse(task.dueDate) }.getOrNull() ?: return task.dueDate
    val reference = runCatching { LocalDate.parse(referenceDate) }.getOrElse { LocalDate.now() }
    val label = when (date) {
        reference -> "今天"
        reference.plusDays(1) -> "明天"
        else -> date.format(DateTimeFormatter.ofPattern("M月d日"))
    }
    return if (task.dueTime.isBlank()) label else "$label ${task.dueTime}"
}

/** Formats a start/end range; a blank start falls back to the end date, and a shared date prints once. */
internal fun taskScheduleLabel(task: Task, referenceDate: String): String {
    if (task.dueDate.isBlank()) {
        return if (task.endDate.isBlank()) "" else dueText(task.copy(dueDate = task.endDate, dueTime = task.endTime), referenceDate)
    }
    val start = dueText(task, referenceDate)
    if (task.endDate.isBlank() || task.endDate == task.dueDate) {
        return if (task.endTime.isBlank() || task.endTime == task.dueTime) start else "$start–${task.endTime}"
    }
    val end = dueText(task.copy(dueDate = task.endDate, dueTime = task.endTime), referenceDate)
    return "$start – $end"
}
