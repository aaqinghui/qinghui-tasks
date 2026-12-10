package com.qinghui.tasks

import com.qinghui.tasks.data.DayPlanItem
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.isExternalCalendarTask
import com.qinghui.tasks.data.repeatOccurrence
import com.qinghui.tasks.data.supportsRepeatExpansion
import com.qinghui.tasks.data.taskTimestamp
import com.qinghui.tasks.interaction.QhControlPolicy
import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.temporal.ChronoUnit
import java.time.temporal.TemporalAdjusters

internal data class WeeklyReviewGroup(
    val projectId: String,
    val completed: List<Task>,
    val unfinished: List<Task>,
    val nextDeadlines: List<Task>,
)

internal fun reviewWeekStart(day: LocalDate): LocalDate = day.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))

internal fun projectWeeklyReview(
    tasks: List<Task>,
    plan: List<DayPlanItem>,
    start: LocalDate,
    zone: ZoneId,
): List<WeeklyReviewGroup> {
    val end = start.plusDays(6)
    val nextStart = end.plusDays(1)
    val nextEnd = nextStart.plusDays(QhControlPolicy.weeklyReviewNextWindowDays.toLong() - 1)
    val cutoff = nextStart.atStartOfDay(zone).toInstant().toEpochMilli()
    val firstInstant = start.atStartOfDay(zone).toInstant().toEpochMilli()
    val activeTasks = tasks.filterNot { it.deleted || isExternalCalendarTask(it) }
    val tasksById = activeTasks.associateBy { it.id }
    val planned = plan.mapNotNull { it.resolve(tasksById) }.distinctBy { it.id }
    val plannedIds = planned.mapTo(hashSetOf()) { it.id }
    val candidates = (activeTasks.flatMap { task ->
        task.reviewOccurrences(start, end, nextEnd, firstInstant, cutoff)
    } + planned).distinctBy { it.id }
    val dateOrder = compareBy<Task> { it.deadlineDate.ifBlank { it.scheduleDate.ifBlank { "9999-12-31" } } }
        .let { order ->
            if (QhControlPolicy.weeklyReviewSortUnfinishedByTitle) order.thenBy { it.title } else order
        }
    fun Task.completedInWeek() = completed && completedAt?.let { it in firstInstant until cutoff } == true
    fun Task.unfinishedAtCutoff() =
        !(QhControlPolicy.weeklyReviewExcludeAbandoned && isAbandoned) &&
            (!completed || completedAt?.let { it >= cutoff } == true)

    return candidates.groupBy { it.projectId }.mapNotNull { (project, group) ->
        val completed = group.filter { it.completedInWeek() }.sortedByDescending { it.completedAt }
        val unfinished = group.filter {
            it.unfinishedAtCutoff() && (it.id in plannedIds || it.deadlineDate.isBetween(start, end) ||
                calendarTaskOverlaps(it, start, end))
        }.sortedWith(dateOrder)
        val next = group.filter { it.unfinishedAtCutoff() && it.deadlineDate.isBetween(nextStart, nextEnd) }.sortedWith(dateOrder)
        WeeklyReviewGroup(project, completed, unfinished, next).takeUnless {
            completed.isEmpty() && unfinished.isEmpty() && next.isEmpty()
        }
    }
}

private fun Task.reviewOccurrences(
    start: LocalDate,
    end: LocalDate,
    nextEnd: LocalDate,
    firstInstant: Long,
    cutoff: Long,
): List<Task> {
    if (!supportsRepeatExpansion()) return listOf(this)
    val scheduled = calendarRepeatOccurrences(this, start, end)
    val dates = linkedSetOf<LocalDate>()
    val instances = repeatConfiguration?.optJSONObject("instances")
    instances?.keys()?.forEach { key ->
        val state = instances.optJSONObject(key) ?: return@forEach
        val completed = taskTimestamp(state.opt("completedTime"))?.let { it in firstInstant until cutoff } == true
        val hasDeadline = !state.isNull("deadlineDate") && state.optString("deadlineDate").isBetween(start, nextEnd)
        if (completed || hasDeadline) runCatching { LocalDate.parse(key) }.getOrNull()?.let(dates::add)
    }
    if (deadlineDate.isNotBlank()) {
        val offset = runCatching { ChronoUnit.DAYS.between(LocalDate.parse(dueDate), LocalDate.parse(deadlineDate)) }.getOrNull()
        if (offset != null) {
            for (day in 0..13) dates += start.plusDays(day.toLong()).minusDays(offset)
        }
    }
    return (scheduled + dates.mapNotNull(::repeatOccurrence)).distinctBy { it.id }
}

private fun String.isBetween(start: LocalDate, end: LocalDate): Boolean =
    isNotBlank() && this >= start.toString() && this <= end.toString()

internal fun completionDateLabel(task: Task): String =
    task.completedAt?.let { Instant.ofEpochMilli(it).atZone(ZoneId.systemDefault()).toLocalDate().toString() }.orEmpty()
