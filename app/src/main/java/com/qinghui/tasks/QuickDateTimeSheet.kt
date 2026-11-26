package com.qinghui.tasks

import com.qinghui.tasks.appearance.QhAppearanceScene
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.qinghui.tasks.design.QhDateCalendarPanel
import com.qinghui.tasks.design.QhDatePickerDialog
import com.qinghui.tasks.design.QhDateShortcut
import com.qinghui.tasks.design.QhHorizontalDivider
import com.qinghui.tasks.design.QhIcon
import com.qinghui.tasks.design.QhIconButton
import com.qinghui.tasks.design.QhIcons
import com.qinghui.tasks.design.QhSwitch
import com.qinghui.tasks.design.QhTextButton
import com.qinghui.tasks.design.QhTimePickerDialog
import com.qinghui.tasks.design.QhTimeRangePickerDialog
import com.qinghui.tasks.design.QhTextButtonVariant
import org.json.JSONObject
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale

internal enum class QuickDateTimeTab(val label: String) {
    Date("日期"),
    Range("时间段"),
}

internal data class QuickDateTimeValue(
    val date: String,
    val dueTime: String,
    val endDate: String,
    val endTime: String,
    val reminderTime: String,
    val repeatJson: String,
    val allDay: Boolean,
)

@Composable
internal fun QuickDateTimeSheet(
    initialDate: String,
    initialDueTime: String,
    initialEndDate: String,
    initialEndTime: String,
    initialReminderTime: String,
    initialRepeatJson: String,
    initialAllDay: Boolean,
    initialTab: QuickDateTimeTab,
    allowRepeat: Boolean = true,
    onDismiss: () -> Unit,
    onApply: (QuickDateTimeValue) -> Unit,
    onClear: () -> Unit,
) = QhAppearanceScene("date") {
    var tab by rememberSaveable { mutableStateOf(initialTab.name) }
    var dateText by rememberSaveable(initialDate) {
        mutableStateOf(initialDate.ifBlank { LocalDate.now().toString() })
    }
    var endDateText by rememberSaveable(initialDate, initialEndDate) {
        mutableStateOf(initialEndDate.ifBlank { dateText })
    }
    fun selectStart(next: LocalDate) {
        val nextDate = next.toString()
        if (endDateText == dateText || endDateText < nextDate) endDateText = nextDate
        dateText = nextDate
    }
    var dueTime by rememberSaveable(initialDate) { mutableStateOf(initialDueTime) }
    var endTime by rememberSaveable(initialEndDate) { mutableStateOf(initialEndTime) }
    var reminderTime by rememberSaveable(initialDate) { mutableStateOf(initialReminderTime) }
    var repeatJson by rememberSaveable(initialDate) { mutableStateOf(initialRepeatJson) }
    var allDay by rememberSaveable(initialDate) { mutableStateOf(initialAllDay) }
    var showDatePicker by rememberSaveable { mutableStateOf(false) }
    var pickEndDate by rememberSaveable { mutableStateOf(false) }
    var showPointTimePicker by remember { mutableStateOf(false) }
    var showRangeTimePicker by remember { mutableStateOf(false) }
    var showReminderTimePicker by remember { mutableStateOf(false) }
    var showRepeatSettings by remember { mutableStateOf(false) }
    val selectedDate = runCatching { LocalDate.parse(dateText) }.getOrElse { LocalDate.now() }
    val endDay = runCatching { LocalDate.parse(endDateText) }.getOrDefault(selectedDate)
    val spanDays = endDay.toEpochDay() - selectedDate.toEpochDay()
    val validRange = spanDays >= 0 && (allDay || (dueTime.isNotBlank() && endTime.isNotBlank() && (spanDays > 0 || endTime > dueTime)))
    val today = LocalDate.now()
    val largeFont = LocalDensity.current.fontScale >= 1.5f
    val shortcuts = listOf(
        QhDateShortcut("今天", today),
        QhDateShortcut("明天", today.plusDays(1)),
        QhDateShortcut("下周一", nextMonday(today)),
    )
    fun selectTab(next: QuickDateTimeTab) {
        tab = next.name
        if (next == QuickDateTimeTab.Range) {
            if (!allDay) {
                if (dueTime.isBlank()) dueTime = "09:00"
                if (endTime.isBlank()) endTime = "10:00"
            }
        }
    }
    fun apply() {
        val range = tab == QuickDateTimeTab.Range.name
        val start = if (range && allDay) "" else dueTime
        val end = if (range && !allDay) endTime else ""
        onApply(
            QuickDateTimeValue(
                date = dateText,
                dueTime = start,
                endDate = if (range) endDateText else "",
                endTime = end,
                reminderTime = reminderTime,
                repeatJson = repeatJson,
                allDay = range && allDay,
            ),
        )
    }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        Box(
            Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.34f)),
            contentAlignment = Alignment.BottomCenter,
        ) {
            Surface(
                modifier = Modifier.fillMaxWidth().fillMaxHeight(0.93f)
                    .testTag("quick-date-time-sheet"),
                shape = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp),
                color = Surface,
                tonalElevation = 0.dp,
            ) {
                Column(Modifier.fillMaxSize().navigationBarsPadding()) {
                    QuickDateTimeTopBar(
                        tab = if (tab == QuickDateTimeTab.Range.name) {
                            QuickDateTimeTab.Range
                        } else {
                            QuickDateTimeTab.Date
                        },
                        onTab = ::selectTab,
                        onClose = onDismiss,
                        onDone = ::apply,
                        confirmEnabled = tab != QuickDateTimeTab.Range.name || validRange,
                    )
                    Column(
                        Modifier.weight(1f).verticalScroll(rememberScrollState())
                            .padding(horizontal = 16.dp, vertical = 12.dp),
                        verticalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        if (tab == QuickDateTimeTab.Date.name) {
                            QhDateCalendarPanel(
                                initialDate = selectedDate,
                                selectedDate = selectedDate,
                                onSelect = ::selectStart,
                                shortcuts = shortcuts,
                            )
                            QuickDateTimeOptionCard(
                                dueTime = dueTime,
                                reminderTime = reminderTime,
                                repeatJson = repeatJson,
                                onTime = { showPointTimePicker = true },
                                onReminder = { showReminderTimePicker = true },
                                onRepeat = { showRepeatSettings = true },
                                allowRepeat = allowRepeat,
                            )
                        } else {
                            if (largeFont) {
                                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                                    QuickRangeDateCard(
                                        date = selectedDate,
                                        modifier = Modifier.fillMaxWidth(),
                                        onClick = { pickEndDate = false; showDatePicker = true },
                                    )
                                    QuickRangeTimeCard(
                                        dueTime = dueTime,
                                        endTime = endTime,
                                        allDay = allDay, daySpan = spanDays,
                                        modifier = Modifier.fillMaxWidth(),
                                        onClick = {
                                            if (!allDay) showRangeTimePicker = true
                                        },
                                    )
                                }
                            } else {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                                ) {
                                    QuickRangeDateCard(
                                        date = selectedDate,
                                        modifier = Modifier.weight(1f),
                                        onClick = { pickEndDate = false; showDatePicker = true },
                                    )
                                    QuickRangeTimeCard(
                                        dueTime = dueTime,
                                        endTime = endTime,
                                        allDay = allDay, daySpan = spanDays,
                                        modifier = Modifier.weight(1f),
                                        onClick = {
                                            if (!allDay) showRangeTimePicker = true
                                        },
                                    )
                                }
                            }
                            QuickDateTimeOptionRow(
                                icon = QhIcons.Filled.CalendarMonth, label = "结束日期", value = endDateText,
                                onClick = { pickEndDate = true; showDatePicker = true }, testTag = "quick-range-end-date",
                            )
                            if (!validRange) Text("结束须晚于开始", color = HighRed, style = MaterialTheme.typography.bodySmall)
                            Surface(
                                modifier = Modifier.fillMaxWidth(),
                                color = ControlSurface,
                                shape = RoundedCornerShape(18.dp),
                            ) {
                                Row(
                                    Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                ) {
                                    Text(
                                        "全天",
                                        modifier = Modifier.weight(1f),
                                        color = if (allDay) Blue else Ink,
                                        style = MaterialTheme.typography.bodyLarge,
                                    )
                                    QhSwitch(
                                        checked = allDay,
                                        onCheckedChange = { enabled ->
                                            allDay = enabled
                                            if (!enabled) {
                                                if (dueTime.isBlank()) dueTime = "09:00"
                                                if (endTime.isBlank()) endTime = "10:00"
                                            }
                                        },
                                    )
                                }
                            }
                            QuickDateTimeOptionCard(
                                dueTime = dueTime,
                                reminderTime = reminderTime,
                                repeatJson = repeatJson,
                                includeTime = false,
                                onTime = {},
                                onReminder = { showReminderTimePicker = true },
                                onRepeat = { showRepeatSettings = true },
                                allowRepeat = allowRepeat,
                            )
                        }
                    }
                    QhHorizontalDivider(color = Line)
                    QhTextButton(
                        onClick = onClear,
                        modifier = Modifier.fillMaxWidth().testTag("quick-date-time-clear"),
                        variant = QhTextButtonVariant.Danger,
                    ) {
                        Text("清除", color = HighRed)
                    }
                }
            }
        }
    }

    if (showDatePicker) {
        QhDatePickerDialog(
            initialDate = if (pickEndDate) endDay else selectedDate,
            title = if (pickEndDate) "结束日期" else "开始日期",
            onSelect = {
                if (pickEndDate) endDateText = it.toString() else selectStart(it)
                showDatePicker = false
            },
            onDismiss = { showDatePicker = false },
            shortcuts = shortcuts,
        )
    }
    if (showPointTimePicker) {
        val (hour, minute) = parseTime(dueTime, 9, 0)
        QhTimePickerDialog(
            initialHour = hour,
            initialMinute = minute,
            onSelect = { selectedHour, selectedMinute ->
                dueTime = formatTime(selectedHour, selectedMinute)
                showPointTimePicker = false
            },
            onDismiss = { showPointTimePicker = false },
            title = "选择时间",
        )
    }
    if (showRangeTimePicker) {
        val (startHour, startMinute) = parseTime(dueTime, 9, 0)
        val (endHour, endMinute) = parseTime(endTime, 10, 0)
        QhTimeRangePickerDialog(
            initialStartHour = startHour,
            initialStartMinute = startMinute,
            initialEndHour = endHour,
            initialEndMinute = endMinute,
            daySpan = spanDays,
            onSelect = { nextStartHour, nextStartMinute, nextEndHour, nextEndMinute ->
                dueTime = formatTime(nextStartHour, nextStartMinute)
                endTime = formatTime(nextEndHour, nextEndMinute)
                showRangeTimePicker = false
            },
            onDismiss = { showRangeTimePicker = false },
        )
    }
    if (showReminderTimePicker) {
        val (hour, minute) = parseTime(reminderTime, 9, 0)
        QhTimePickerDialog(
            initialHour = hour,
            initialMinute = minute,
            onSelect = { selectedHour, selectedMinute ->
                reminderTime = formatTime(selectedHour, selectedMinute)
                showReminderTimePicker = false
            },
            onDismiss = { showReminderTimePicker = false },
            title = "提醒时间",
        )
    }
    if (showRepeatSettings) {
        RepeatSettingsSheet(
            currentJson = repeatJson,
            baseDate = dateText,
            onDismiss = { showRepeatSettings = false },
            onApply = {
                repeatJson = it
                showRepeatSettings = false
            },
        )
    }
}

@Composable
private fun QuickDateTimeTopBar(
    tab: QuickDateTimeTab,
    onTab: (QuickDateTimeTab) -> Unit,
    onClose: () -> Unit,
    onDone: () -> Unit,
    confirmEnabled: Boolean,
) {
    Row(
        Modifier.fillMaxWidth().height(58.dp).padding(horizontal = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        QhIconButton(onClick = onClose) {
            QhIcon(QhIcons.Filled.Close, contentDescription = "关闭日期时间设置", tint = Ink)
        }
        Row(
            modifier = Modifier.weight(1f),
            horizontalArrangement = Arrangement.spacedBy(24.dp, Alignment.CenterHorizontally),
        ) {
            QuickDateTimeTab.entries.forEach { item ->
                QuickDateTimeTabButton(
                    label = item.label,
                    selected = item == tab,
                    onClick = { onTab(item) },
                    testTag = if (item == QuickDateTimeTab.Date) "quick-date-tab" else "quick-time-range-tab",
                )
            }
        }
        QhIconButton(enabled = confirmEnabled, onClick = onDone) {
            QhIcon(QhIcons.Filled.Check, contentDescription = "完成日期时间设置", tint = Blue)
        }
    }
}

@Composable
private fun QuickDateTimeTabButton(
    label: String,
    selected: Boolean,
    onClick: () -> Unit,
    testTag: String,
) {
    Column(
        modifier = Modifier
            .height(52.dp)
            .testTag(testTag)
            .clickable(
                interactionSource = remember { MutableInteractionSource() },
                indication = null,
                onClick = onClick,
            ),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Bottom,
    ) {
        Text(
            label,
            modifier = Modifier.padding(bottom = 7.dp),
            color = if (selected) Blue else MutedStrong,
            style = MaterialTheme.typography.titleMedium,
            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
        )
        Box(
            Modifier.width(52.dp).height(3.dp)
                .background(if (selected) Blue else Color.Transparent, RoundedCornerShape(2.dp)),
        )
    }
}

@Composable
private fun QuickRangeDateCard(
    date: LocalDate,
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    QuickRangeCard(modifier = modifier, onClick = onClick, tag = "quick-range-date-card") {
        Text("日期", color = MutedStrong, style = MaterialTheme.typography.labelLarge)
        Spacer(Modifier.height(8.dp))
        Text(
            date.format(DateTimeFormatter.ofPattern("M月d日, EEE", Locale.CHINA)),
            color = Blue,
            style = MaterialTheme.typography.titleLarge,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
        )
        Spacer(Modifier.height(5.dp))
        Text(
            calendarAgendaDateLabel(date.toString()),
            color = Muted,
            style = MaterialTheme.typography.bodySmall,
        )
    }
}

@Composable
private fun QuickRangeTimeCard(
    dueTime: String,
    endTime: String,
    allDay: Boolean,
    daySpan: Long,
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    val rangeLabel = when {
        allDay -> "全天"
        dueTime.isBlank() || endTime.isBlank() -> "开始–结束"
        else -> "$dueTime - $endTime"
    }
    val duration = durationLabel(dueTime, endTime, daySpan)
    QuickRangeCard(
        modifier = modifier,
        enabled = !allDay,
        onClick = onClick,
        tag = "quick-range-time-card",
    ) {
        Text("时间", color = if (allDay) Muted else MutedStrong, style = MaterialTheme.typography.labelLarge)
        Spacer(Modifier.height(8.dp))
        Text(
            rangeLabel,
            color = if (allDay) Muted else Blue,
            style = MaterialTheme.typography.titleLarge,
            maxLines = 2,
        )
        Spacer(Modifier.height(5.dp))
        Text(
            if (allDay) "不设具体时间" else duration,
            color = Muted,
            style = MaterialTheme.typography.bodySmall,
        )
    }
}

@Composable
private fun QuickRangeCard(
    modifier: Modifier,
    enabled: Boolean = true,
    onClick: () -> Unit,
    tag: String,
    content: @Composable ColumnScope.() -> Unit,
) {
    Surface(
        modifier = modifier.heightIn(min = 126.dp).testTag(tag).clickable(enabled = enabled, onClick = onClick),
        color = ControlSurface,
        shape = RoundedCornerShape(18.dp),
    ) {
        Column(Modifier.fillMaxWidth().padding(14.dp), content = content)
    }
}

@Composable
private fun QuickDateTimeOptionCard(
    dueTime: String,
    reminderTime: String,
    repeatJson: String,
    includeTime: Boolean = true,
    allowRepeat: Boolean = true,
    onTime: () -> Unit,
    onReminder: () -> Unit,
    onRepeat: () -> Unit,
) {
    Surface(
        modifier = Modifier.fillMaxWidth(),
        color = ControlSurface,
        shape = RoundedCornerShape(18.dp),
    ) {
        Column(Modifier.fillMaxWidth()) {
            if (includeTime) {
                QuickDateTimeOptionRow(
                    icon = QhIcons.Filled.AccessTime,
                    label = "时间",
                    value = dueTime.ifBlank { "未设置" },
                    onClick = onTime,
                    testTag = "quick-date-time-row",
                )
                QhHorizontalDivider(color = Line.copy(alpha = 0.7f))
            }
            QuickDateTimeOptionRow(
                icon = QhIcons.Filled.Notifications,
                label = "提醒",
                value = reminderTime.ifBlank { "无" },
                onClick = onReminder,
                testTag = "quick-date-reminder-row",
            )
            if (allowRepeat) {
                QhHorizontalDivider(color = Line.copy(alpha = 0.7f))
                QuickDateTimeOptionRow(
                    icon = QhIcons.Filled.Repeat,
                    label = "重复",
                    value = repeatJsonSummary(repeatJson),
                    onClick = onRepeat,
                    testTag = "quick-date-repeat-row",
                )
            }
        }
    }
}

@Composable
private fun QuickDateTimeOptionRow(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    label: String,
    value: String,
    onClick: () -> Unit,
    testTag: String,
) {
    Row(
        Modifier.fillMaxWidth().heightIn(min = 54.dp).testTag(testTag).clickable(onClick = onClick)
            .padding(horizontal = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        QhIcon(icon, contentDescription = null, tint = Blue, modifier = Modifier.size(21.dp))
        Spacer(Modifier.width(12.dp))
        Text(label, modifier = Modifier.weight(1f), color = Ink, style = MaterialTheme.typography.bodyLarge)
        Text(value, color = if (value == "无" || value == "未设置") Muted else Blue, style = MaterialTheme.typography.bodyLarge)
    }
}

private fun nextMonday(today: LocalDate): LocalDate =
    today.plusDays(((8 - today.dayOfWeek.value) % 7).let { if (it == 0) 7 else it }.toLong())

private fun parseTime(value: String, fallbackHour: Int, fallbackMinute: Int): Pair<Int, Int> {
    val parts = value.split(':')
    val hour = parts.getOrNull(0)?.toIntOrNull()?.coerceIn(0, 23) ?: fallbackHour
    val minute = parts.getOrNull(1)?.toIntOrNull()?.coerceIn(0, 59) ?: fallbackMinute
    return hour to minute
}

private fun formatTime(hour: Int, minute: Int): String = "%02d:%02d".format(Locale.ROOT, hour, minute)

private fun durationLabel(start: String, end: String, daySpan: Long): String {
    val startMinutes = start.substringBefore(':').toIntOrNull()?.times(60)
        ?.plus(start.substringAfter(':', "0").toIntOrNull() ?: 0) ?: return "未设置时长"
    val endMinutes = end.substringBefore(':').toIntOrNull()?.times(60)
        ?.plus(end.substringAfter(':', "0").toIntOrNull() ?: 0) ?: return "未设置时长"
    val total = daySpan * 24 * 60 + endMinutes - startMinutes
    if (total <= 0) return "未设置时长"
    return "持续 ${total / 60}小时${total % 60}分钟"
}

private fun repeatJsonSummary(json: String): String {
    if (json.isBlank()) return "无"
    val config = runCatching { JSONObject(json) }.getOrNull() ?: return "无"
    if (!config.optBoolean("enabled", false)) return "无"
    val unit = when (config.optString("type")) {
        "daily" -> "天"
        "weekly" -> "周"
        "monthly" -> "月"
        "yearly" -> "年"
        else -> ""
    }
    val interval = config.optInt("interval", 1).coerceAtLeast(1)
    return if (unit.isBlank()) "重复" else if (interval == 1) "每$unit" else "每${interval}$unit"
}
