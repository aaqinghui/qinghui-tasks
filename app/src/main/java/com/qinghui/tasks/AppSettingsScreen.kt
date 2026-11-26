package com.qinghui.tasks

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhOrder
import com.qinghui.tasks.appearance.qhStyle
import com.qinghui.tasks.design.QhControl
import com.qinghui.tasks.design.QhRadius
import com.qinghui.tasks.design.QhIcons as Icons
import androidx.compose.material3.ExperimentalMaterial3Api
import com.qinghui.tasks.design.QhFilterChip as FilterChip
import com.qinghui.tasks.design.QhHorizontalDivider as HorizontalDivider
import com.qinghui.tasks.design.QhIcon as Icon
import com.qinghui.tasks.design.QhIconButton as IconButton
import androidx.compose.material3.MaterialTheme
import com.qinghui.tasks.design.QhRadioButton as RadioButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import com.qinghui.tasks.design.QhTopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
internal fun AppSettingsScreen(
    settings: AppSettings,
    onBack: () -> Unit,
    onOpenAppearance: () -> Unit,
    onMainTabsChanged: (List<MainTabId>) -> Unit,
    onCompletedModeChanged: (CompletedTasksMode) -> Unit,
    onCalendarMaxTasksChanged: (Int) -> Unit,
    onCalendarTitleCharsChanged: (Int) -> Unit,
    onCalendarTaskTextSizeChanged: (CalendarTaskTextSize) -> Unit,
    onOpenCompletedTasks: () -> Unit,
    onOpenSync: () -> Unit,
    onOpenExternalCalendars: () -> Unit,
    onOpenAbout: () -> Unit,
) {
    val context = LocalContext.current
    val order = qhOrder("settings", listOf("display", "account"))
    Scaffold(
        containerColor = Canvas,
        topBar = {
            QhTopAppBar(
                title = {
                    Text("设置", fontWeight = FontWeight.Bold)
                },
                navigationIcon = {
                    IconButton(onClick = onBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "返回")
                    }
                },
            )
        },
    ) { innerPadding ->
        LazyColumn(
            modifier = Modifier.fillMaxSize().padding(innerPadding).testTag("settings-list"),
            contentPadding = androidx.compose.foundation.layout.PaddingValues(
                start = 16.dp,
                end = 16.dp,
                top = 8.dp,
                bottom = 32.dp,
            ),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            for (group in order) {
                if (group == "display") {
                    item("appearance") {
                        SettingsSectionTitle("外观与导航")
                        SettingsSurface {
                            SettingsActionRow(
                                icon = Icons.Filled.Palette,
                                title = "外观",
                                description = if (settings.appearance.preset == "compact") "紧凑布局" else "清爽分组",
                                onClick = onOpenAppearance,
                            )
                        }
                    }
                    item("calendarDisplay") {
                        SettingsSectionTitle("日历显示")
                        SettingsSurface {
                            Column(Modifier.padding(horizontal = 16.dp, vertical = 14.dp)) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    SettingsIcon(Icons.Filled.CalendarMonth)
                                    Spacer(Modifier.width(12.dp))
                                    Column(Modifier.weight(1f)) {
                                        Text("月视图任务", style = MaterialTheme.typography.titleSmall)
                                        Text(
                                            "控制每个日期格显示的任务数量、标题长度和字号",
                                            color = MutedStrong,
                                            style = MaterialTheme.typography.bodySmall,
                                        )
                                    }
                                }
                                Spacer(Modifier.height(10.dp))
                                Text("每天最多任务", style = MaterialTheme.typography.titleSmall)
                                FlowRow(
                                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                                    verticalArrangement = Arrangement.spacedBy(4.dp),
                                ) {
                                    calendarTaskLimitRange.forEach { value ->
                                        FilterChip(
                                            selected = settings.calendarDisplay.maxTasksPerDay == value,
                                            onClick = { onCalendarMaxTasksChanged(value) },
                                            label = { Text("$value 项") },
                                        )
                                    }
                                }
                                HorizontalDivider(Modifier.padding(vertical = 14.dp))
                                Text("标题最多字数", style = MaterialTheme.typography.titleSmall)
                                Text(
                                    "超出后直接截断，完整标题仍会保存在任务里",
                                    color = MutedStrong,
                                    style = MaterialTheme.typography.bodySmall,
                                )
                                Spacer(Modifier.height(8.dp))
                                FlowRow(
                                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                                    verticalArrangement = Arrangement.spacedBy(4.dp),
                                ) {
                                    listOf(4, 6, 8, 10, 12, 16).forEach { value ->
                                        FilterChip(
                                            selected = settings.calendarDisplay.maxTitleChars == value,
                                            onClick = { onCalendarTitleCharsChanged(value) },
                                            label = { Text("$value 字") },
                                        )
                                    }
                                }
                                HorizontalDivider(Modifier.padding(vertical = 14.dp))
                                Text("月视图任务字号", style = MaterialTheme.typography.titleSmall)
                                Text(
                                    "只影响月历任务条，字号会与系统字体缩放叠加",
                                    color = MutedStrong,
                                    style = MaterialTheme.typography.bodySmall,
                                )
                                Spacer(Modifier.height(8.dp))
                                FlowRow(
                                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                                    verticalArrangement = Arrangement.spacedBy(4.dp),
                                ) {
                                    CalendarTaskTextSize.entries.forEach { size ->
                                        FilterChip(
                                            selected = settings.calendarDisplay.taskTextSize == size,
                                            onClick = { onCalendarTaskTextSizeChanged(size) },
                                            label = { Text(size.title) },
                                        )
                                    }
                                }
                            }
                        }
                    }

                    item("navigation") {
                        SettingsSectionTitle("主导航")
                        SettingsSurface {
                            Column(Modifier.padding(horizontal = 16.dp, vertical = 14.dp)) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    SettingsIcon(Icons.Filled.SettingsSuggest)
                                    Spacer(Modifier.width(12.dp))
                                    Column(Modifier.weight(1f)) {
                                        Text("底栏页面", style = MaterialTheme.typography.titleSmall)
                                        Text(
                                            "至少保留一个页面，可调整显示顺序",
                                            color = MutedStrong,
                                            style = MaterialTheme.typography.bodySmall,
                                        )
                                    }
                                }
                                Spacer(Modifier.height(8.dp))
                                settings.mainTabs.forEachIndexed { index, tab ->
                                    MainTabSettingRow(
                                        tab = tab,
                                        index = index,
                                        count = settings.mainTabs.size,
                                        onMoveUp = {
                                            onMainTabsChanged(settings.mainTabs.move(index, index - 1))
                                        },
                                        onMoveDown = {
                                            onMainTabsChanged(settings.mainTabs.move(index, index + 1))
                                        },
                                        onRemove = {
                                            if (settings.mainTabs.size > 1) {
                                                onMainTabsChanged(settings.mainTabs - tab)
                                            }
                                        },
                                    )
                                }
                                val hiddenTabs = MainTabId.entries.filterNot { it in settings.mainTabs }
                                if (hiddenTabs.isNotEmpty()) {
                                    HorizontalDivider(Modifier.padding(vertical = 8.dp))
                                    Text(
                                        "可添加页面",
                                        color = MutedStrong,
                                        style = MaterialTheme.typography.labelMedium,
                                    )
                                    hiddenTabs.forEach { tab ->
                                        Row(
                                            modifier = Modifier.fillMaxWidth()
                                                .clip(RoundedCornerShape(12.dp))
                                                .clickable {
                                                    onMainTabsChanged(settings.mainTabs + tab)
                                                }
                                                .padding(horizontal = 8.dp, vertical = 12.dp),
                                            verticalAlignment = Alignment.CenterVertically,
                                        ) {
                                            Icon(Icons.Filled.Add, contentDescription = null, tint = Blue)
                                            Spacer(Modifier.width(10.dp))
                                            Text(tab.title, modifier = Modifier.weight(1f))
                                            Text(
                                                "添加",
                                                color = Blue,
                                                style = MaterialTheme.typography.labelLarge,
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }

                    item("completed") {
                        SettingsSectionTitle("已完成任务")
                        SettingsSurface {
                            Column(Modifier.padding(horizontal = 16.dp, vertical = 14.dp)) {
                                CompletedTasksMode.entries.forEach { mode ->
                                    Row(
                                        modifier = Modifier.fillMaxWidth()
                                            .clip(RoundedCornerShape(12.dp))
                                            .clickable { onCompletedModeChanged(mode) }
                                            .padding(vertical = 10.dp, horizontal = 6.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                    ) {
                                        RadioButton(
                                            selected = settings.completedTasksMode == mode,
                                            onClick = { onCompletedModeChanged(mode) },
                                        )
                                        Spacer(Modifier.width(8.dp))
                                        Column(Modifier.weight(1f)) {
                                            Text(mode.title, style = MaterialTheme.typography.titleSmall)
                                            Text(
                                                mode.description,
                                                color = MutedStrong,
                                                style = MaterialTheme.typography.bodySmall,
                                            )
                                        }
                                    }
                                }
                                HorizontalDivider(Modifier.padding(vertical = 8.dp))
                                SettingsActionRow(
                                    icon = Icons.Filled.TaskAlt,
                                    title = "查看已完成任务",
                                    description = "所有已完成任务都会保留在这里",
                                    onClick = onOpenCompletedTasks,
                                )
                            }
                        }
                    }

                } else {
                    item("account") {
                        SettingsSectionTitle("账号与数据")
                        SettingsSurface {
                            Column {
                                SettingsActionRow(
                                    icon = Icons.Filled.CloudSync,
                                    title = "同步与备份",
                                    description = "清辉服务器、思源、S3、冲突和本地备份",
                                    onClick = onOpenSync,
                                )
                                HorizontalDivider(Modifier.padding(horizontal = 16.dp))
                                SettingsActionRow(
                                    icon = Icons.Filled.CalendarMonth,
                                    title = "外部日历订阅",
                                    description = "通过 ICS / WebCal 或 CalDAV 订阅只读日程",
                                    onClick = onOpenExternalCalendars,
                                )
                                HorizontalDivider(Modifier.padding(horizontal = 16.dp))
                                SettingsActionRow(
                                    icon = Icons.Filled.Info,
                                    title = "关于清辉清单",
                                    description = "版本 ${appVersionName(context)} · 多用户任务与日程",
                                    onClick = onOpenAbout,
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
internal fun SettingsSectionTitle(title: String) {
    Text(
        title,
        modifier = Modifier.padding(start = 4.dp, top = qhStyle(QhRole.Heading).space(12.dp), bottom = 7.dp),
        color = qhStyle(QhRole.Heading).accent?.emphasis ?: MutedStrong,
        style = MaterialTheme.typography.labelLarge,
    )
}

@Composable
internal fun SettingsSurface(content: @Composable () -> Unit) {
    val style = qhStyle(QhRole.Card)
    Surface(
        modifier = Modifier.fillMaxWidth(),
        color = style.accent?.soft ?: com.qinghui.tasks.Surface,
        shape = style.shape(QhRadius.lg),
        tonalElevation = 0.dp,
        content = content,
    )
}

@Composable
private fun SettingsIcon(icon: ImageVector) {
    Box(
        Modifier.size(34.dp).clip(RoundedCornerShape(11.dp))
            .background(ControlSurface),
        contentAlignment = Alignment.Center,
    ) {
        Icon(icon, contentDescription = null, tint = MutedStrong, modifier = Modifier.size(19.dp))
    }
}

@Composable
private fun MainTabSettingRow(
    tab: MainTabId,
    index: Int,
    count: Int,
    onMoveUp: () -> Unit,
    onMoveDown: () -> Unit,
    onRemove: () -> Unit,
) {
    Row(
        modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            Modifier.size(28.dp).clip(CircleShape)
                .background(ControlSurface),
            contentAlignment = Alignment.Center,
        ) {
            Text("${index + 1}", color = MutedStrong, fontSize = 11.sp, fontWeight = FontWeight.Bold)
        }
        Spacer(Modifier.width(10.dp))
        Text(tab.title, modifier = Modifier.weight(1f), style = MaterialTheme.typography.titleSmall)
        IconButton(onClick = onMoveUp, enabled = index > 0) {
            Icon(Icons.Filled.ArrowUpward, contentDescription = "上移${tab.title}")
        }
        IconButton(onClick = onMoveDown, enabled = index < count - 1) {
            Icon(Icons.Filled.ArrowDownward, contentDescription = "下移${tab.title}")
        }
        IconButton(onClick = onRemove, enabled = count > 1) {
            Icon(Icons.Filled.Remove, contentDescription = "隐藏${tab.title}")
        }
    }
}

@Composable
internal fun SettingsActionRow(
    icon: ImageVector,
    title: String,
    description: String,
    onClick: () -> Unit,
) {
    val style = qhStyle(QhRole.Row)
    Row(
        modifier = Modifier.fillMaxWidth().heightIn(min = QhControl.minTouch)
            .clip(style.shape(QhRadius.sm)).clickable(onClick = onClick)
            .padding(horizontal = 16.dp, vertical = style.space(14.dp)),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        SettingsIcon(icon)
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.titleSmall)
            Text(
                description,
                color = MutedStrong,
                style = MaterialTheme.typography.bodySmall,
            )
        }
        Icon(
            Icons.Filled.ChevronRight,
            contentDescription = null,
            tint = style.accent?.emphasis ?: MutedStrong,
            modifier = Modifier.size(16.dp),
        )
    }
}

private fun <T> List<T>.move(from: Int, to: Int): List<T> {
    if (from !in indices || to !in indices || from == to) return this
    return toMutableList().apply {
        add(to, removeAt(from))
    }
}
