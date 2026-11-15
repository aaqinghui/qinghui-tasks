package com.qinghui.tasks

import android.app.DatePickerDialog
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material3.Button
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun RepeatSettingsSheet(
    currentJson: String,
    baseDate: String,
    onDismiss: () -> Unit,
    onApply: (String) -> Unit,
) {
    val context = LocalContext.current
    val base = remember(baseDate) {
        runCatching { LocalDate.parse(baseDate) }.getOrElse { LocalDate.now() }
    }
    var draftJson by remember(currentJson, baseDate) { mutableStateOf(currentJson) }
    var intervalText by remember(currentJson, baseDate) {
        mutableStateOf(
            runCatching { JSONObject(currentJson).optInt("interval", 1) }
                .getOrDefault(1)
                .coerceAtLeast(1)
                .toString(),
        )
    }
    var endCountText by remember(currentJson, baseDate) {
        mutableStateOf(
            runCatching { JSONObject(currentJson).optInt("endCount", 1) }
                .getOrDefault(1)
                .coerceAtLeast(1)
                .toString(),
        )
    }
    var monthDayMenuExpanded by remember { mutableStateOf(false) }
    val config = remember(draftJson) {
        runCatching { JSONObject(draftJson) }.getOrElse { JSONObject() }
    }
    val enabled = config.optBoolean("enabled", false)
    val type = config.optString("type")
    val interval = intervalText.toIntOrNull()
    val weekDays = remember(draftJson) {
        config.optJSONArray("weekDays")?.let { array ->
            (0 until array.length()).map { array.optInt(it) }.filter { it in 0..6 }.distinct().sorted()
        }.orEmpty()
    }
    val monthDays = remember(draftJson) {
        config.optJSONArray("monthDays")?.let { array ->
            (0 until array.length()).map { array.optInt(it) }.filter { it in 1..31 }.distinct().sorted()
        }.orEmpty()
    }
    val endType = config.optString("endType", "never")
    val endDate = config.optString("endDate", "")
    val intervalUnit = when (type) {
        "daily" -> "天"
        "weekly" -> "周"
        "monthly" -> "月"
        "yearly" -> "年"
        else -> "次"
    }
    val intervalValid = !enabled || (interval != null && interval in 1..99)
    val endValid = !enabled || when (endType) {
        "date" -> runCatching { LocalDate.parse(endDate) >= base }.getOrDefault(false)
        "count" -> endCountText.toIntOrNull()?.let { it in 1..9999 } == true
        else -> true
    }
    fun update(block: (JSONObject) -> Unit) {
        val next = runCatching { JSONObject(draftJson) }.getOrElse { JSONObject() }
        block(next)
        draftJson = next.toString()
    }
    fun selectType(nextType: String) {
        if (nextType.isBlank()) {
            draftJson = ""
            intervalText = "1"
            endCountText = "1"
        } else {
            draftJson = simpleRepeatConfig(nextType, base.toString(), draftJson)
            intervalText = "1"
        }
    }
    val sheetInteraction = remember { MutableInteractionSource() }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        Box(
            Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.32f))
                .clickable(
                    interactionSource = remember { MutableInteractionSource() },
                    indication = null,
                    onClick = onDismiss,
                ),
            contentAlignment = Alignment.BottomCenter,
        ) {
            Surface(
                modifier = Modifier.fillMaxWidth().then(
                    if (enabled) Modifier.fillMaxHeight(0.9f) else Modifier.heightIn(max = 360.dp),
                )
                    .clickable(interactionSource = sheetInteraction, indication = null, onClick = {})
                    .imePadding(),
                color = themeTintedSurface(0.78f),
                shape = androidx.compose.foundation.shape.RoundedCornerShape(
                    topStart = 28.dp,
                    topEnd = 28.dp,
                ),
            ) {
                Column(Modifier.fillMaxSize()) {
                    Box(
                        Modifier.fillMaxWidth().padding(top = 8.dp, bottom = 2.dp),
                        contentAlignment = Alignment.Center,
                    ) {
                        Box(
                            Modifier.width(38.dp).height(4.dp)
                                .background(Line, androidx.compose.foundation.shape.RoundedCornerShape(2.dp)),
                        )
                    }
                    Row(
                        Modifier.fillMaxWidth().padding(start = 20.dp, end = 8.dp, top = 2.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Column(Modifier.weight(1f)) {
                            Text("重复", color = Ink, style = MaterialTheme.typography.titleLarge)
                            Text(
                                "按日期动态生成，不会提前创建未来任务",
                                color = Muted,
                                style = MaterialTheme.typography.labelMedium,
                            )
                        }
                        IconButton(onClick = onDismiss) {
                            Icon(Icons.Filled.Close, contentDescription = "关闭重复设置", tint = MutedStrong)
                        }
                    }
                    HorizontalDivider(color = Line)
                    Column(
                        Modifier.weight(1f).verticalScroll(rememberScrollState())
                            .padding(horizontal = 20.dp, vertical = 14.dp),
                        verticalArrangement = Arrangement.spacedBy(14.dp),
                    ) {
                        Text("频率", color = Ink, style = MaterialTheme.typography.titleSmall)
                        FlowRow(
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                            verticalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            listOf(
                                "" to "不重复",
                                "daily" to "每天",
                                "weekly" to "每周",
                                "monthly" to "每月",
                                "yearly" to "每年",
                            ).forEach { (value, label) ->
                                CategoryChip(label, enabled && type == value) {
                                    selectType(value)
                                }
                            }
                        }
                        if (enabled && type !in setOf("daily", "weekly", "monthly", "yearly")) {
                            Surface(color = BlueSoft, shape = androidx.compose.foundation.shape.RoundedCornerShape(14.dp)) {
                                Text(
                                    "当前规则：${repeatRuleLabel(draftJson)}。选择上方频率可改为常用规则。",
                                    modifier = Modifier.padding(horizontal = 12.dp, vertical = 10.dp),
                                    color = BluePressed,
                                    style = MaterialTheme.typography.bodySmall,
                                )
                            }
                        }
                        if (enabled) {
                            Text("重复间隔", color = Ink, style = MaterialTheme.typography.titleSmall)
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(9.dp),
                            ) {
                                Text("每", color = Muted, fontSize = 13.sp)
                                OutlinedTextField(
                                    value = intervalText,
                                    onValueChange = { input ->
                                        val digits = input.filter(Char::isDigit).take(2)
                                        intervalText = digits
                                        digits.toIntOrNull()?.takeIf { it in 1..99 }?.let { value ->
                                            update { it.put("interval", value) }
                                        }
                                    },
                                    modifier = Modifier.width(82.dp),
                                    singleLine = true,
                                    isError = !intervalValid,
                                    shape = androidx.compose.foundation.shape.RoundedCornerShape(13.dp),
                                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                                )
                                Text(intervalUnit, color = Muted, fontSize = 13.sp)
                                if (!intervalValid) {
                                    Text("请输入 1–99", color = HighRed, fontSize = 11.sp)
                                }
                            }
                        }
                        if (enabled && type == "weekly") {
                            Text("星期", color = Ink, style = MaterialTheme.typography.titleSmall)
                            FlowRow(
                                horizontalArrangement = Arrangement.spacedBy(7.dp),
                                verticalArrangement = Arrangement.spacedBy(7.dp),
                            ) {
                                listOf("日", "一", "二", "三", "四", "五", "六").forEachIndexed { day, label ->
                                    CategoryChip("周$label", day in weekDays) {
                                        val days = weekDays.toMutableSet()
                                        if (day in days) {
                                            if (days.size > 1) days.remove(day)
                                        } else {
                                            days.add(day)
                                        }
                                        update {
                                            it.put("weekDays", JSONArray().apply {
                                                days.sorted().forEach(::put)
                                            })
                                        }
                                    }
                                }
                            }
                        }
                        if (enabled && type == "monthly") {
                            val selectedDay = monthDays.firstOrNull() ?: base.dayOfMonth
                            Text("每月日期", color = Ink, style = MaterialTheme.typography.titleSmall)
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp),
                            ) {
                                Box {
                                    TextButton(onClick = { monthDayMenuExpanded = true }) {
                                        Text("每月 $selectedDay 日", color = Blue)
                                        Icon(
                                            Icons.Filled.KeyboardArrowDown,
                                            contentDescription = null,
                                            tint = Blue,
                                            modifier = Modifier.size(18.dp),
                                        )
                                    }
                                    DropdownMenu(
                                        expanded = monthDayMenuExpanded,
                                        onDismissRequest = { monthDayMenuExpanded = false },
                                    ) {
                                        (1..31).forEach { day ->
                                            DropdownMenuItem(
                                                text = { Text("$day 日") },
                                                onClick = {
                                                    update {
                                                        it.put("monthDays", JSONArray().put(day))
                                                    }
                                                    monthDayMenuExpanded = false
                                                },
                                            )
                                        }
                                    }
                                }
                                TextButton(onClick = {
                                    update { it.put("monthDays", JSONArray().put(31)) }
                                }) {
                                    Text("月末", color = if (selectedDay == 31) Blue else Muted)
                                }
                            }
                            Text(
                                "选择 31 日时，2 月等短月份自动落在当月最后一天。",
                                color = Muted,
                                fontSize = 11.sp,
                            )
                        }
                        if (enabled && type == "yearly") {
                            Text("每年日期", color = Ink, style = MaterialTheme.typography.titleSmall)
                            Text(
                                "每年 ${base.monthValue} 月 ${base.dayOfMonth} 日；修改任务日期可同步调整。",
                                color = Muted,
                                fontSize = 12.sp,
                            )
                        }
                        if (enabled) {
                            Text("结束条件", color = Ink, style = MaterialTheme.typography.titleSmall)
                            FlowRow(
                                horizontalArrangement = Arrangement.spacedBy(8.dp),
                                verticalArrangement = Arrangement.spacedBy(8.dp),
                            ) {
                                listOf(
                                    "never" to "永不结束",
                                    "date" to "指定日期",
                                    "count" to "重复次数",
                                ).forEach { (value, label) ->
                                    CategoryChip(label, endType == value) {
                                        update { next ->
                                            next.put("endType", value)
                                            when (value) {
                                                "date" -> {
                                                    next.put("endDate", endDate.ifBlank { base.toString() })
                                                    next.remove("endCount")
                                                }
                                                "count" -> {
                                                    endCountText = endCountText.toIntOrNull()
                                                        ?.takeIf { it in 1..9999 }
                                                        ?.toString() ?: "1"
                                                    next.put("endCount", endCountText.toIntOrNull() ?: 1)
                                                    next.remove("endDate")
                                                }
                                                else -> {
                                                    next.remove("endDate")
                                                    next.remove("endCount")
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            when (endType) {
                                "date" -> Row(
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                                ) {
                                    TextButton(onClick = {
                                        val initial = runCatching { LocalDate.parse(endDate) }
                                            .getOrElse { base }
                                        DatePickerDialog(
                                            context,
                                            { _, year, month, day ->
                                                update {
                                                    it.put(
                                                        "endDate",
                                                        "%04d-%02d-%02d".format(year, month + 1, day),
                                                    )
                                                }
                                            },
                                            initial.year,
                                            initial.monthValue - 1,
                                            initial.dayOfMonth,
                                        ).show()
                                    }) {
                                        Text(
                                            endDate.ifBlank { "选择结束日期" },
                                            color = if (endValid) Blue else HighRed,
                                        )
                                    }
                                    if (!endValid) {
                                        Text("结束日期不能早于任务日期", color = HighRed, fontSize = 11.sp)
                                    }
                                }
                                "count" -> Row(
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                                ) {
                                    OutlinedTextField(
                                        value = endCountText,
                                        onValueChange = { input ->
                                            val digits = input.filter(Char::isDigit).take(4)
                                            endCountText = digits
                                            digits.toIntOrNull()?.takeIf { it in 1..9999 }?.let { value ->
                                                update { it.put("endCount", value) }
                                            }
                                        },
                                        modifier = Modifier.width(98.dp),
                                        singleLine = true,
                                        isError = !endValid,
                                        shape = androidx.compose.foundation.shape.RoundedCornerShape(13.dp),
                                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                                    )
                                    Text("次后结束", color = Muted, fontSize = 12.sp)
                                }
                            }
                        }
                        if (enabled) {
                            Surface(
                                color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.72f),
                                shape = androidx.compose.foundation.shape.RoundedCornerShape(14.dp),
                            ) {
                                Text(
                                    "修改单次重复任务时，会询问是只改本次还是整个系列。完成、跳过也分别记录在对应日期。",
                                    modifier = Modifier.padding(horizontal = 12.dp, vertical = 10.dp),
                                    color = MutedStrong,
                                    style = MaterialTheme.typography.bodySmall,
                                )
                            }
                        }
                    }
                    HorizontalDivider(color = Line)
                    Row(
                        Modifier.fillMaxWidth().navigationBarsPadding()
                            .padding(horizontal = 14.dp, vertical = 8.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        TextButton(
                            onClick = {
                                draftJson = ""
                                intervalText = "1"
                                endCountText = "1"
                                onApply("")
                            },
                            enabled = enabled,
                        ) {
                            Text("清除重复", color = if (enabled) HighRed else Muted)
                        }
                        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            TextButton(onClick = onDismiss) { Text("取消") }
                            Button(
                                onClick = { onApply(draftJson) },
                                enabled = intervalValid && endValid,
                                shape = androidx.compose.foundation.shape.RoundedCornerShape(15.dp),
                            ) {
                                Text("完成")
                            }
                        }
                    }
                }
            }
        }
    }
}
