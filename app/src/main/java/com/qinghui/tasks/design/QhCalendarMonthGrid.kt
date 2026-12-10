// Month grid shared with harmony/entry/src/main/ets/components/QhCalendarMonthGrid.ets. Cell
// geometry, slot counts, task-bar thresholds and overflow rules come from QhInteractionRules
// (design/parity/interaction-rules.json) so both platforms collapse and expand identically.
// One draw pass interpolates each row from a collapsed dot to an expanded title bar using the
// expansion fraction; title size is fitted to the measured cell and maxTitleChars. Annotated
// (lunar/holiday) cells shrink the date circle to keep the secondary line.
package com.qinghui.tasks.design

import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhMonthDatesStartAligned
import com.qinghui.tasks.appearance.qhStyle
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.padding
import androidx.compose.ui.draw.clip
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.State
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.qinghui.tasks.Blue
import com.qinghui.tasks.CalendarDisplaySettings
import com.qinghui.tasks.Green
import com.qinghui.tasks.HolidayRed
import com.qinghui.tasks.Ink
import com.qinghui.tasks.Muted
import com.qinghui.tasks.MutedStrong
import com.qinghui.tasks.calendarMonthCellSlotHeight
import com.qinghui.tasks.calendarTaskDisplayTitle
import com.qinghui.tasks.data.LunarDayAnnotation
import com.qinghui.tasks.data.LunarDayBadge
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.isExternalCalendarTask
import com.qinghui.tasks.interaction.QhInteractionRules
import com.qinghui.tasks.monthGridDates
import java.time.LocalDate
import java.time.YearMonth

@Composable
internal fun QhCalendarMonthGrid(
    month: YearMonth,
    selectedDate: String,
    tasksByDate: Map<LocalDate, List<Task>>,
    categories: List<TaskCategory>,
    schedule: Boolean,
    display: CalendarDisplaySettings,
    expansion: State<Float>,
    headingHeight: Dp,
    rowHeight: Dp,
    onDateSelect: (String) -> Unit,
    modifier: Modifier = Modifier,
    annotations: Map<LocalDate, LunarDayAnnotation> = emptyMap(),
    annotatedHeading: Boolean = false,
    showWeekDivider: Boolean = false,
) {
    val dates = remember(month) { monthGridDates(month) }
    Column(modifier.fillMaxWidth()) {
        QhCalendarWeekdayHeader()
        dates.chunked(7).forEach { week ->
            QhCalendarWeekRow(
                month = month,
                week = week,
                selectedDate = selectedDate,
                tasksByDate = tasksByDate,
                categories = categories,
                schedule = schedule,
                display = display,
                annotations = annotations,
                annotatedHeading = annotatedHeading,
                expansion = expansion,
                headingHeight = headingHeight,
                onDateSelect = onDateSelect,
                modifier = Modifier.fillMaxWidth().height(rowHeight),
                showTopDivider = showWeekDivider,
            )
        }
    }
}

@Composable
internal fun QhCalendarWeekRow(
    month: YearMonth,
    week: List<LocalDate>,
    selectedDate: String,
    tasksByDate: Map<LocalDate, List<Task>>,
    categories: List<TaskCategory>,
    schedule: Boolean,
    display: CalendarDisplaySettings,
    expansion: State<Float>,
    headingHeight: Dp,
    onDateSelect: (String) -> Unit,
    modifier: Modifier = Modifier,
    annotations: Map<LocalDate, LunarDayAnnotation> = emptyMap(),
    annotatedHeading: Boolean = false,
    showTopDivider: Boolean = true,
) {
    val weeklyRule = (qhStyle(QhRole.Line).accent?.emphasis ?: com.qinghui.tasks.Line).copy(alpha = 0.65f)
    val rule = if (showTopDivider) Modifier.drawWithCache {
        val stroke = 0.5.dp.toPx()
        onDrawBehind { drawLine(weeklyRule, Offset.Zero, Offset(size.width, 0f), stroke) }
    } else Modifier
    Row(modifier.fillMaxWidth().then(rule)) {
        week.forEach { day ->
            QhCalendarDayCell(
                date = day,
                selected = day.toString() == selectedDate,
                today = day == LocalDate.now(),
                inMonth = YearMonth.from(day) == month,
                tasks = tasksByDate[day].orEmpty(),
                categories = categories,
                schedule = schedule,
                display = display,
                annotation = annotations[day],
                annotatedHeading = annotatedHeading,
                expansion = expansion,
                headingHeight = headingHeight,
                modifier = Modifier.weight(1f).fillMaxHeight(),
                onSelect = onDateSelect,
            )
        }
    }
}

@Composable
internal fun QhCalendarWeekdayHeader() {
    Row(Modifier.fillMaxWidth()) {
        listOf("一", "二", "三", "四", "五", "六", "日").forEach { label ->
            Box(Modifier.weight(1f).height(28.dp), contentAlignment = Alignment.Center) {
                Text(label, color = MutedStrong, style = MaterialTheme.typography.labelSmall)
            }
        }
    }
}

@Composable
internal fun QhCalendarDayCell(
    date: LocalDate,
    selected: Boolean,
    today: Boolean,
    inMonth: Boolean,
    tasks: List<Task>,
    categories: List<TaskCategory>,
    schedule: Boolean,
    display: CalendarDisplaySettings,
    expansion: State<Float>,
    headingHeight: Dp,
    modifier: Modifier,
    onSelect: (String) -> Unit,
    annotation: LunarDayAnnotation? = null,
    annotatedHeading: Boolean = false,
) {
    val dateStyle = qhStyle(QhRole.Date)
    val left = qhMonthDatesStartAligned()
    val primary = dateStyle.accent?.fill ?: qhActionFill()
    val pill = if (dateStyle.customRadius) dateStyle.shape(QhRadius.pill) else CircleShape
    val foreground = when {
        selected -> qhAccentContentColor(primary)
        inMonth -> Ink
        else -> Muted
    }
    val secondary = annotation?.secondary.orEmpty()
    val badge = annotation?.badge
    val badgeLabel = when (badge) {
        LunarDayBadge.Rest -> "休"
        LunarDayBadge.Work -> "班"
        null -> ""
    }
    // Keep the secondary line subordinate to the date and cap its growth so 3-5 character
    // holiday names still fit in a 7-column month cell at large system font sizes.
    val fontScale = LocalDensity.current.fontScale
    val secondaryScale = minOf(fontScale, 1.25f)
    val secondaryFontSize = (10f * secondaryScale / fontScale).sp
    val secondaryLineHeight = (13f * secondaryScale / fontScale).sp
    val badgeScale = minOf(fontScale, 1f)
    val badgeFontSize = (9f * badgeScale / fontScale).sp
    val badgeLineHeight = (11f * badgeScale / fontScale).sp
    // Annotated days trade a slightly smaller circle for the secondary line below it.
    val dateCircle = when {
        annotatedHeading && headingHeight >= 48.dp -> 36.dp
        annotatedHeading -> 30.dp
        headingHeight > 40.dp -> 40.dp
        else -> 30.dp
    }
    Column(
        modifier.testTag("month-day-$date").semantics(mergeDescendants = true) {
            this.selected = selected
            // TalkBack reads the cell as one node: date, lunar/holiday note, task count and titles.
            contentDescription = buildString {
                append(date)
                if (secondary.isNotEmpty()) append("，").append(secondary)
                if (badgeLabel.isNotEmpty()) append("，").append(badgeLabel)
                append("，").append(tasks.size).append("项日程")
                tasks.take(6).forEach { append("，").append(it.title) }
            }
        }.clickable(
            interactionSource = remember { MutableInteractionSource() },
            indication = null,
            role = Role.Button,
            onClick = { onSelect(date.toString()) },
        ),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Box(
            Modifier.fillMaxWidth().height(headingHeight).padding(start = if (left) QhSpacing.xxs else 0.dp),
            contentAlignment = if (left) Alignment.CenterStart else Alignment.Center,
        ) {
            Column(
                modifier = Modifier.fillMaxWidth(),
                horizontalAlignment = if (left) Alignment.Start else Alignment.CenterHorizontally,
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = if (left) Arrangement.Start else Arrangement.Center,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Box(
                        Modifier.size(dateStyle.space(dateCircle))
                            .clip(pill)
                            .then(when {
                                selected -> Modifier.background(primary)
                                today -> Modifier.border(1.25.dp, dateStyle.accent?.emphasis ?: Blue, pill)
                                else -> Modifier
                            }),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(
                            date.dayOfMonth.toString(),
                            color = foreground,
                            style = MaterialTheme.typography.labelLarge,
                            fontWeight = if (selected || today) FontWeight.SemiBold else FontWeight.Normal,
                        )
                    }
                }
                if (secondary.isNotEmpty()) {
                    Text(
                        secondary,
                        modifier = Modifier.fillMaxWidth().padding(horizontal = 1.dp),
                        color = when {
                            !inMonth -> Muted
                            annotation?.statutoryHoliday == true -> HolidayRed
                            !annotation?.holidayName.isNullOrEmpty() -> Ink
                            else -> MutedStrong
                        },
                        style = MaterialTheme.typography.labelSmall.copy(
                            fontSize = secondaryFontSize,
                            lineHeight = secondaryLineHeight,
                        ),
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        textAlign = if (left) TextAlign.Start else TextAlign.Center,
                    )
                } else if (annotatedHeading) {
                    // Keep every date circle on the same baseline when only some cells carry text.
                    Spacer(Modifier.height(with(LocalDensity.current) { secondaryLineHeight.toDp() }))
                }
            }
            if (badgeLabel.isNotEmpty()) {
                Text(
                    badgeLabel,
                    modifier = Modifier.align(Alignment.TopEnd).padding(top = 1.dp, end = 1.dp),
                    color = if (badge == LunarDayBadge.Rest) HolidayRed else MutedStrong,
                    style = MaterialTheme.typography.labelSmall.copy(
                        fontSize = badgeFontSize,
                        lineHeight = badgeLineHeight,
                    ),
                    fontWeight = FontWeight.Medium,
                    maxLines = 1,
                )
            }
        }
        QhCalendarTaskMarks(
            tasks = tasks,
            categories = categories,
            schedule = schedule && inMonth,
            display = display,
            expansion = expansion,
            modifier = Modifier.fillMaxWidth().weight(1f),
        )
    }
}

@Composable
internal fun QhCalendarTaskMarks(
    tasks: List<Task>,
    categories: List<TaskCategory>,
    schedule: Boolean,
    display: CalendarDisplaySettings,
    expansion: State<Float>,
    modifier: Modifier,
) {
    val textMeasurer = rememberTextMeasurer()
    val density = LocalDensity.current
    val ink = Ink
    val muted = MutedStrong
    val eventStyle = qhStyle(QhRole.Event)
    val corner = if (eventStyle.customRadius) {
        eventStyle.corner(QhInteractionRules.calendarTaskBarCorner.dp)
    } else {
        QhInteractionRules.calendarTaskBarCorner.dp
    }
    val leftAligned = qhMonthDatesStartAligned()
    val fallback = eventStyle.accent?.fill ?: Green
    val colors = remember(tasks, categories, fallback, eventStyle.accent) {
        val categoryColors = categories.associate { category ->
            category.id to runCatching {
                Color(android.graphics.Color.parseColor(category.color))
            }.getOrDefault(fallback)
        }
        tasks.map {
            if (isExternalCalendarTask(it)) {
                it.qhExternalAccent(fallback)
            } else {
                eventStyle.accent?.fill ?: categoryColors[it.categoryId] ?: fallback
            }
        }
    }
    // A single draw pass covers both states: expansion interpolates dots into bars, and the title
    // font is fitted to the measured cell width/height; the overflow badge shares the last row.
    Box(modifier.clipToBounds().drawWithCache {
        val gap = QhInteractionRules.calendarTaskBarGap.dp.toPx()
        val left = (if (leftAligned) QhInteractionRules.calendarTaskCellPadding.dp else 1.dp).toPx()
        val barWidth = (size.width - 2 * left).coerceAtLeast(1f)
        val slotCount = QhInteractionRules.calendarMonthCellSlotCount(
            tasks.size,
            display.maxTasksPerDay,
        )
        val visibleCount = QhInteractionRules.calendarMonthVisibleTaskCount(
            tasks.size,
            display.maxTasksPerDay,
        )
        val overflow = QhInteractionRules.calendarMonthOverflowCount(
            tasks.size,
            display.maxTasksPerDay,
        )
        val slotHeight = calendarMonthCellSlotHeight(size.height, slotCount, gap)
        val overflowBadgeWidth = QhInteractionRules.calendarOverflowBadgeWidth.dp.toPx()
        val textAreaWidth = (barWidth - QhInteractionRules.calendarTaskTitleInset.dp.toPx())
            .coerceAtLeast(1f)
        val slotHeightDp = with(density) { slotHeight.toDp().value }
        val textAreaWidthDp = with(density) { textAreaWidth.toDp().value }
        val fontSizeDp = QhInteractionRules.calendarMonthTitleFontSize(
            QhInteractionRules.calendarTaskTitlePreferredFont,
            textAreaWidthDp,
            display.maxTitleChars,
            slotHeightDp,
            QhInteractionRules.calendarTaskTitleMinFont,
        )
        val fontSize = fontSizeDp / density.fontScale
        val lineHeight = (fontSizeDp * QhInteractionRules.calendarTaskTitleLineFactor) / density.fontScale
        val rendered = tasks.take(visibleCount).mapIndexed { index, task ->
            val rowTextWidth = if (overflow > 0 && index == visibleCount - 1) {
                (textAreaWidth - overflowBadgeWidth - gap).coerceAtLeast(1f)
            } else {
                textAreaWidth
            }
            textMeasurer.measure(
                calendarTaskDisplayTitle(task.title, display.maxTitleChars),
                TextStyle(
                    color = if (task.completed) muted else ink,
                    fontSize = fontSize.sp,
                    lineHeight = lineHeight.sp,
                    letterSpacing = (-0.1).sp,
                    textDecoration = if (task.completed) TextDecoration.LineThrough else TextDecoration.None,
                ),
                maxLines = 1,
                overflow = TextOverflow.Clip,
                constraints = Constraints(maxWidth = rowTextWidth.toInt().coerceAtLeast(1)),
            )
        }
        val more = overflow.takeIf { it > 0 }?.let {
            textMeasurer.measure(
                "+$it",
                TextStyle(color = muted, fontSize = fontSize.sp, fontWeight = FontWeight.Medium),
            )
        }
        onDrawBehind {
            // Non-schedule grids render final bars; schedule grids follow the collapse/expand
            // fraction supplied by the pager.
            val fraction = if (schedule) expansion.value else 1f
            val expanded = schedule && fraction >= 1f
            val showTaskBars = QhInteractionRules.calendarMonthShowsTaskBars(expanded) &&
                slotHeight >= 8.dp.toPx()
            val dot = QhInteractionRules.calendarTaskDotSize.dp.toPx()
            val dotCount = minOf(QhInteractionRules.calendarTaskMaxDots, tasks.size)
            val slots = if (showTaskBars) maxOf(slotCount, dotCount) else dotCount
            clipRect {
                repeat(slots) { index ->
                    val visibleTask = index < visibleCount
                    val lastOverflowTask = visibleTask && index == visibleCount - 1 && more != null
                    val fade = if (index < dotCount) 1f else 1f - fraction
                    if (fade <= 0f) return@repeat
                    val tint = if (visibleTask) colors[index] else muted
                    val dotX = if (leftAligned) {
                        left + index * QhInteractionRules.calendarTaskDotGap.dp.toPx()
                    } else {
                        size.width / 2 +
                            (index - (dotCount - 1) / 2f) *
                            QhInteractionRules.calendarTaskDotGap.dp.toPx() - dot / 2
                    }
                    val x = mix(left, dotX, fraction)
                    val y = mix(index * (slotHeight + gap), dot, fraction)
                    val width = mix(barWidth, dot, fraction)
                    val height = mix(slotHeight, dot, fraction)
                    if (visibleTask) {
                        drawRoundRect(
                            tint.copy(alpha = mix(0.13f, 1f, fraction) * fade),
                            Offset(x, y),
                            Size(width, height),
                            CornerRadius(if (fraction == 1f) dot / 2 else corner.toPx()),
                        )
                    }
                    if (fraction < 1f) {
                        if (visibleTask) {
                            drawRoundRect(
                                tint.copy(alpha = (1f - fraction) * fade),
                                Offset(x, y),
                                Size(QhInteractionRules.calendarTaskBarStripe.dp.toPx(), height),
                                CornerRadius(QhInteractionRules.calendarTaskStripeCorner.dp.toPx()),
                            )
                            clipRect(
                                left = x + QhInteractionRules.calendarTaskBarStripe.dp.toPx(),
                                top = y,
                                right = (x + width - if (lastOverflowTask) {
                                    overflowBadgeWidth + gap
                                } else {
                                    0f
                                }).coerceAtLeast(x + QhInteractionRules.calendarTaskBarStripe.dp.toPx() + 1f),
                                bottom = y + height,
                            ) {
                                drawText(
                                    rendered[index],
                                    topLeft = Offset(
                                        x + QhInteractionRules.calendarTaskBarStripe.dp.toPx(),
                                        y + (height - rendered[index].size.height) / 2,
                                    ),
                                    alpha = (1f - fraction) * fade,
                                )
                            }
                        }
                        if (lastOverflowTask) {
                            val overflowLayout = more ?: return@repeat
                            val overflowFade = 1f - fraction
                            val badgeX = (x + width - overflowBadgeWidth).coerceAtLeast(x)
                            drawRoundRect(
                                muted.copy(
                                    alpha = QhInteractionRules.calendarOverflowBadgeAlpha * overflowFade,
                                ),
                                Offset(badgeX, y),
                                Size(overflowBadgeWidth, height),
                                CornerRadius(corner.toPx()),
                            )
                            drawText(
                                overflowLayout,
                                topLeft = Offset(
                                    badgeX + (overflowBadgeWidth - overflowLayout.size.width) / 2f,
                                    y + (height - overflowLayout.size.height) / 2,
                                ),
                                alpha = overflowFade,
                            )
                        }
                    }
                }
            }
        }
    })
}

private fun mix(start: Float, end: Float, fraction: Float): Float = start + (end - start) * fraction
