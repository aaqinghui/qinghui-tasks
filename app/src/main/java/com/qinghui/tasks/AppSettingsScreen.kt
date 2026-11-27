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
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import com.qinghui.tasks.design.QhSpacing
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import com.qinghui.tasks.design.QhControl
import com.qinghui.tasks.design.QhSettingsActionRow
import com.qinghui.tasks.design.QhSettingsIconTile
import com.qinghui.tasks.design.QhSettingsSurface
import com.qinghui.tasks.design.QhIcons as Icons
import androidx.compose.material3.ExperimentalMaterial3Api
import com.qinghui.tasks.design.QhFilterChip as FilterChip
import com.qinghui.tasks.design.QhHorizontalDivider as HorizontalDivider
import com.qinghui.tasks.design.QhIcon as Icon
import com.qinghui.tasks.design.QhIconButton as IconButton
import androidx.compose.material3.MaterialTheme
import com.qinghui.tasks.design.QhRadioButton as RadioButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import com.qinghui.tasks.design.QhTopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
internal fun SettingsOptionsScreen(
    destination: SettingsDestination,
    settings: AppSettings,
    onBack: () -> Unit,
    onMainTabsChanged: (List<MainTabId>) -> Unit,
    onCompletedModeChanged: (CompletedTasksMode) -> Unit,
    onCalendarMaxTasksChanged: (Int) -> Unit,
    onCalendarTitleCharsChanged: (Int) -> Unit,
    onCalendarTaskTextSizeChanged: (CalendarTaskTextSize) -> Unit,
    onOpenCompletedTasks: () -> Unit,
) {
    Scaffold(
        modifier = Modifier.blockPlanningPageBackground(),
        containerColor = Canvas,
        topBar = {
            QhTopAppBar(
                title = {
                    Text(destination.homeLabel, fontWeight = FontWeight.Bold)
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
            item {
                when (destination) {
                    SettingsDestination.CalendarDisplay -> {
                        QhSettingsSurface {
                            Column(Modifier.padding(horizontal = 16.dp, vertical = 14.dp)) {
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
                                Spacer(Modifier.height(QhSpacing.md))
                                Text("标题最多字数", style = MaterialTheme.typography.titleSmall)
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
                                Spacer(Modifier.height(QhSpacing.md))
                                Text("月视图任务字号", style = MaterialTheme.typography.titleSmall)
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
                    SettingsDestination.MainTabs -> {
                        QhSettingsSurface {
                            Column(Modifier.padding(horizontal = 16.dp, vertical = 14.dp)) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    QhSettingsIconTile(Icons.Filled.SettingsSuggest)
                                    Spacer(Modifier.width(12.dp))
                                    Column(Modifier.weight(1f)) {
                                        Text("底栏页面", style = MaterialTheme.typography.titleSmall)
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
                    SettingsDestination.CompletedOptions -> {
                        QhSettingsSurface {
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
                                QhSettingsActionRow(
                                    icon = Icons.Filled.TaskAlt,
                                    title = "查看已完成任务",
                                    onClick = onOpenCompletedTasks,
                                )
                            }
                        }
                    }
                    else -> Unit
                }
            }
        }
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

private fun <T> List<T>.move(from: Int, to: Int): List<T> {
    if (from !in indices || to !in indices || from == to) return this
    return toMutableList().apply {
        add(to, removeAt(from))
    }
}
