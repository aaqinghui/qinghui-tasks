package com.qinghui.tasks.data

import com.qinghui.tasks.interaction.QhInteractionRules

data class ExternalCalendarSubscription(
    val id: String,
    val kind: String,
    val name: String,
    val url: String,
    val username: String,
    val color: String,
    val enabled: Boolean,
    val status: String,
    val lastError: String,
    val lastSyncedAt: String,
    val calendars: List<ExternalCalendarInfo>,
)

data class ExternalCalendarInfo(
    val id: String,
    val name: String,
    val description: String,
    val color: String,
    val enabled: Boolean,
    val readOnly: Boolean,
)

data class ExternalEventOccurrence(
    val id: String,
    val subscriptionId: String,
    val calendarId: String,
    val calendarName: String,
    val calendarColor: String,
    val uid: String,
    val recurrenceId: String,
    val title: String,
    val description: String,
    val location: String,
    val startDate: String,
    val endDate: String,
    val startTime: String,
    val endTime: String,
    val allDay: Boolean,
    val timezone: String,
    val status: String,
    val url: String,
    val sourceName: String,
    val recurring: Boolean,
)

internal const val EXTERNAL_CALENDAR_ID_PREFIX = "external::"

/**
 * Projects a read-only calendar event into a Task for the shared calendar UI. The synthetic id
 * prefix and the `external` project/category mark it as non-persisted: write paths must reject or
 * skip these rows, and they never enter the task database or sync outbox.
 */
internal fun ExternalEventOccurrence.asCalendarTask(): Task {
    val details = buildList {
        if (location.isNotBlank()) add(location)
        if (description.isNotBlank()) add(description)
        if (sourceName.isNotBlank()) add("来自 $sourceName")
    }.joinToString("\n")
    return Task(
        id = EXTERNAL_CALENDAR_ID_PREFIX + id,
        title = title.ifBlank { "未命名日程" },
        note = details,
        dueDate = startDate,
        dueTime = startTime,
        endDate = endDate,
        endTime = endTime,
        priority = TaskPriority.NONE,
        categoryId = "external",
        projectId = "external",
        completed = false,
        pinned = false,
        createdAt = java.time.Instant.now().toString(),
        updatedAt = System.currentTimeMillis(),
        dirty = false,
        externalCalendarColor = calendarColor,
    )
}

internal fun isExternalCalendarTask(task: Task): Boolean =
    // Id prefix, not project id: calendar events shown in a normal list must still be read-only.
    task.id.startsWith(EXTERNAL_CALENDAR_ID_PREFIX)

internal fun List<ExternalEventOccurrence>.eventForTaskId(taskId: String): ExternalEventOccurrence? =
    firstOrNull { event -> taskId == EXTERNAL_CALENDAR_ID_PREFIX + event.id }

internal fun calendarTaskLimitForMonth(
    tasks: List<Task>,
    maxTasks: Int,
): List<Task> = tasks
    // Same sort key and cap on both platforms so a month cell shows the same entries on devices.
    .sortedBy {
        QhInteractionRules.calendarMonthEntrySortKey(it.completed, it.scheduleTime, it.title)
    }
    .take(maxTasks)
