package com.qinghui.tasks.commands

import com.qinghui.tasks.calendarRepeatOccurrences
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskRowEdit
import com.qinghui.tasks.data.isExternalCalendarTask
import com.qinghui.tasks.data.repeatOccurrence
import com.qinghui.tasks.data.supportsRepeatExpansion
import org.json.JSONObject
import java.time.Duration
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit

internal val scheduleClock: DateTimeFormatter = DateTimeFormatter.ofPattern("HH:mm")

internal data class ScheduleWindow(val start: LocalDateTime, val end: LocalDateTime) {
    init { require(end > start) }

    val minutes: Long get() = Duration.between(start, end).toMinutes()
    fun overlaps(other: ScheduleWindow): Boolean = start < other.end && other.start < end
    fun timeLabel(): String {
        val endLabel = if (start.toLocalDate() == end.toLocalDate()) end.format(scheduleClock)
        else "${end.toLocalDate()} ${end.format(scheduleClock)}"
        return "${start.toLocalDate()} ${start.format(scheduleClock)}–$endLabel"
    }
}

internal fun Task.timedWindow(): ScheduleWindow? {
    val date = runCatching { LocalDate.parse(scheduleDate) }.getOrNull() ?: return null
    val last = runCatching { LocalDate.parse(endDate) }.getOrDefault(date)
    if (scheduleTime.isBlank()) {
        if (!isExternalCalendarTask(this)) return null
        return ScheduleWindow(date.atStartOfDay(), maxOf(date, last).plusDays(1).atStartOfDay())
    }
    val time = runCatching { LocalTime.parse(scheduleTime) }.getOrNull() ?: return null
    val start = if (dueTime.isBlank()) last.atTime(time) else date.atTime(time)
    val end = runCatching { last.atTime(LocalTime.parse(endTime)) }.getOrNull()
    return ScheduleWindow(start, end?.takeIf { it > start } ?: start.plusMinutes(dateSpanMinutes()))
}

private fun Task.dateSpanMinutes(): Long {
    val span = runCatching { ChronoUnit.DAYS.between(LocalDate.parse(scheduleDate), LocalDate.parse(endDate)) }
        .getOrDefault(0).coerceAtLeast(0)
    return span * 24 * 60 + 30
}

internal fun Task.defaultScheduleMinutes(): Long = timedWindow()?.minutes ?: dateSpanMinutes()

internal fun proposedSchedule(task: Task, start: LocalDateTime, durationMinutes: Long? = null): ScheduleWindow =
    ScheduleWindow(start, start.plusMinutes(durationMinutes ?: task.defaultScheduleMinutes()))

internal fun findScheduleConflicts(
    tasks: List<Task>,
    target: Task,
    proposed: ScheduleWindow,
): List<Pair<Task, ScheduleWindow>> {
    val lastDay = proposed.end.minusNanos(1).toLocalDate()
    return tasks.asSequence()
        .filterNot { it.deleted || it.completed || it.isAbandoned }
        .flatMap { task ->
            if (task.supportsRepeatExpansion()) {
                calendarRepeatOccurrences(task, proposed.start.toLocalDate(), lastDay).asSequence()
            } else sequenceOf(task)
        }
        .filterNot { it.id == target.id || it.completed || it.isAbandoned }
        .mapNotNull { task -> task.timedWindow()?.takeIf(proposed::overlaps)?.let { task to it } }
        .distinctBy { it.first.id }
        .sortedBy { it.second.start }
        .toList()
}

internal fun Task.resolveSchedulingTarget(key: TaskSelectionId): Task? {
    if (id != key.taskId || deleted || isExternalCalendarTask(this)) return null
    return key.occurrenceDate?.let { repeatOccurrence(LocalDate.parse(it)) } ?: takeIf { key.occurrenceDate == null }
}

internal data class ScheduleFields(val date: String, val time: String, val endDate: String, val endTime: String) {
    fun putInto(state: JSONObject) {
        state.put("date", date)
        state.put("time", time.ifBlank { JSONObject.NULL })
        state.put("endDate", endDate.ifBlank { JSONObject.NULL })
        state.put("endTime", endTime.ifBlank { JSONObject.NULL })
    }

    companion object {
        fun of(task: Task) = ScheduleFields(task.dueDate, task.dueTime, task.endDate, task.endTime)
        fun of(window: ScheduleWindow) = ScheduleFields(
            window.start.toLocalDate().toString(),
            window.start.format(scheduleClock),
            window.end.toLocalDate().toString(),
            window.end.format(scheduleClock),
        )
    }
}

private val occurrenceScheduleKeys = listOf("date", "time", "endDate", "endTime")

internal fun Task.applySchedule(key: TaskSelectionId, fields: ScheduleFields): Task =
    key.occurrenceDate?.let { withRepeatOverride(it, fields::putInto) }
        ?: copy(
            dueDate = fields.date, dueTime = fields.time, endDate = fields.endDate, endTime = fields.endTime,
            allDay = fields.time.isBlank() && fields.endTime.isBlank(),
        )

internal fun TaskRowEdit.undoSchedule(key: TaskSelectionId, current: Task): Task {
    val latest = checkNotNull(current.resolveSchedulingTarget(key)) { "任务已不可用" }
    val expected = checkNotNull(after.resolveSchedulingTarget(key))
    check(ScheduleFields.of(latest) == ScheduleFields.of(expected)) { "排期已再次变更，无法撤销" }
    val originalDate = key.occurrenceDate ?: return current.applySchedule(key, ScheduleFields.of(before))
    val prior = before.repeatConfiguration?.optJSONObject("instances")?.optJSONObject(originalDate)
    return current.withRepeatOverride(originalDate) { state ->
        occurrenceScheduleKeys.forEach { field ->
            if (prior?.has(field) == true) state.put(field, prior.get(field)) else state.remove(field)
        }
    }
}
