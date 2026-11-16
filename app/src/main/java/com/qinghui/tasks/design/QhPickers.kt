package com.qinghui.tasks.design

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.pager.PageSize
import androidx.compose.foundation.pager.VerticalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ChevronLeft
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import java.time.LocalDate
import java.time.YearMonth
import java.time.format.DateTimeFormatter
import java.util.Locale
import com.qinghui.tasks.Blue
import com.qinghui.tasks.BlueSoft
import com.qinghui.tasks.Ink
import com.qinghui.tasks.Line
import com.qinghui.tasks.Muted
import com.qinghui.tasks.MutedStrong
import com.qinghui.tasks.Surface as QinghuiSurface

@Composable
internal fun QhDatePickerDialog(
    initialDate: LocalDate,
    onSelect: (LocalDate) -> Unit,
    onDismiss: () -> Unit,
    title: String = "选择日期",
    allowClear: Boolean = false,
    onClear: () -> Unit = {},
) {
    var selected by remember { mutableStateOf(initialDate) }
    var month by remember { mutableStateOf(YearMonth.from(initialDate)) }
    val today = LocalDate.now()
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        Surface(
            modifier = Modifier.fillMaxWidth(0.92f).clip(RoundedCornerShape(QhRadius.xl)),
            color = QinghuiSurface,
            shape = RoundedCornerShape(QhRadius.xl),
            tonalElevation = 0.dp,
        ) {
            Column(Modifier.padding(QhSpacing.lg), verticalArrangement = Arrangement.spacedBy(QhSpacing.md)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        title,
                        modifier = Modifier.weight(1f),
                        color = Ink,
                        style = MaterialTheme.typography.titleLarge,
                    )
                    QhIconButton(onClick = onDismiss) {
                        Icon(Icons.Filled.Close, contentDescription = "关闭")
                    }
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    QhIconButton(onClick = { month = month.minusMonths(1) }) {
                        Icon(Icons.Filled.ChevronLeft, contentDescription = "上个月")
                    }
                    Text(
                        "${month.year}年${month.monthValue}月",
                        modifier = Modifier.weight(1f),
                        color = Ink,
                        textAlign = TextAlign.Center,
                        style = MaterialTheme.typography.titleMedium,
                    )
                    QhIconButton(onClick = { month = month.plusMonths(1) }) {
                        Icon(Icons.Filled.ChevronRight, contentDescription = "下个月")
                    }
                }
                Row(Modifier.fillMaxWidth()) {
                    listOf("一", "二", "三", "四", "五", "六", "日").forEach { weekday ->
                        Text(
                            weekday,
                            modifier = Modifier.weight(1f),
                            color = Muted,
                            textAlign = TextAlign.Center,
                            style = MaterialTheme.typography.labelMedium,
                        )
                    }
                }
                val firstDayOffset = month.atDay(1).dayOfWeek.value - 1
                val daysInMonth = month.lengthOfMonth()
                repeat(6) { row ->
                    Row(Modifier.fillMaxWidth()) {
                        repeat(7) { column ->
                            val day = row * 7 + column - firstDayOffset + 1
                            Box(
                                modifier = Modifier.weight(1f).aspectRatio(1f),
                                contentAlignment = Alignment.Center,
                            ) {
                                if (day in 1..daysInMonth) {
                                    val date = month.atDay(day)
                                    val selectedDay = date == selected
                                    val isToday = date == today
                                    Box(
                                        modifier = Modifier
                                            .width(38.dp)
                                            .height(38.dp)
                                            .clip(CircleShape)
                                            .background(if (selectedDay) Blue else Color.Transparent)
                                            .then(
                                                if (isToday && !selectedDay) {
                                                    Modifier.border(1.dp, Blue, CircleShape)
                                                } else {
                                                    Modifier
                                                },
                                            )
                                            .clickable { selected = date },
                                        contentAlignment = Alignment.Center,
                                    ) {
                                        Text(
                                            day.toString(),
                                            color = if (selectedDay) Color.White else Ink,
                                            style = MaterialTheme.typography.bodyMedium,
                                            fontWeight = if (selectedDay) FontWeight.SemiBold else FontWeight.Normal,
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs),
                ) {
                    if (allowClear) {
                        QhTextButton(
                            onClick = {
                                onClear()
                                onDismiss()
                            },
                        ) { Text("不设日期") }
                    }
                    Spacer(Modifier.weight(1f))
                    QhTextButton(onClick = onDismiss) { Text("取消") }
                    QhButton(onClick = { onSelect(selected) }) { Text("完成") }
                }
            }
        }
    }
}

@Composable
internal fun QhTimePickerDialog(
    initialHour: Int,
    initialMinute: Int,
    onSelect: (hour: Int, minute: Int) -> Unit,
    onDismiss: () -> Unit,
    title: String = "选择时间",
) {
    var hour by remember { mutableStateOf(initialHour.coerceIn(0, 23)) }
    var minute by remember { mutableStateOf(initialMinute.coerceIn(0, 59)) }
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        Surface(
            modifier = Modifier.fillMaxWidth(0.78f).clip(RoundedCornerShape(QhRadius.xl)),
            color = QinghuiSurface,
            shape = RoundedCornerShape(QhRadius.xl),
            tonalElevation = 0.dp,
        ) {
            Column(
                modifier = Modifier.padding(QhSpacing.lg),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(QhSpacing.md),
            ) {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        title,
                        modifier = Modifier.weight(1f),
                        color = Ink,
                        style = MaterialTheme.typography.titleLarge,
                    )
                    QhIconButton(onClick = onDismiss) {
                        Icon(Icons.Filled.Close, contentDescription = "关闭")
                    }
                }
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.Center,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    QhWheelPicker(
                        values = (0..23).toList(),
                        initial = hour,
                        modifier = Modifier.width(86.dp),
                        onValueChange = { hour = it },
                    )
                    Text(
                        ":",
                        modifier = Modifier.padding(horizontal = QhSpacing.sm),
                        color = Ink,
                        style = MaterialTheme.typography.headlineMedium,
                    )
                    QhWheelPicker(
                        values = (0..59).toList(),
                        initial = minute,
                        modifier = Modifier.width(86.dp),
                        onValueChange = { minute = it },
                    )
                }
                Text(
                    "%02d:%02d".format(Locale.ROOT, hour, minute),
                    color = Blue,
                    style = MaterialTheme.typography.titleLarge,
                )
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.End,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    QhTextButton(onClick = onDismiss) { Text("取消") }
                    QhButton(onClick = { onSelect(hour, minute) }) { Text("完成") }
                }
            }
        }
    }
}

@Composable
private fun QhWheelPicker(
    values: List<Int>,
    initial: Int,
    onValueChange: (Int) -> Unit,
    modifier: Modifier = Modifier,
) {
    val initialPage = values.indexOf(initial).coerceAtLeast(0)
    val state = rememberPagerState(initialPage = initialPage) { values.size }
    LaunchedEffect(state.currentPage) {
        values.getOrNull(state.currentPage)?.let(onValueChange)
    }
    Box(
        modifier = modifier.height(200.dp),
        contentAlignment = Alignment.Center,
    ) {
        Box(
            Modifier.fillMaxWidth().height(44.dp).clip(RoundedCornerShape(QhRadius.md))
                .background(BlueSoft.copy(alpha = 0.7f)),
        )
        VerticalPager(
            state = state,
            modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(vertical = 80.dp),
            pageSize = PageSize.Fixed(44.dp),
            pageSpacing = 0.dp,
        ) { page ->
            Box(Modifier.fillMaxWidth().height(44.dp), contentAlignment = Alignment.Center) {
                Text(
                    values.getOrNull(page)?.toString()?.padStart(2, '0').orEmpty(),
                    color = Ink,
                    style = MaterialTheme.typography.titleMedium,
                )
            }
        }
    }
}
