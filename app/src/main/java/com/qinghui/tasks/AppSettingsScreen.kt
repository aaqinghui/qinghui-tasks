// Detail screens for the settings shortcuts: bottom-bar tabs, calendar display, completed
// behavior and trash retention. Each edit writes AppPreferences directly; SettingsShellHost owns
// navigation and Back.
// Turning holidays off also disables observances, and main-tab edits keep at least one tab.
// Limits/retention options come from QhControlPolicy/QhInteractionRules.
// Harmony counterpart: pages/SettingsPlaceholderPage.ets.
package com.qinghui.tasks

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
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
import com.qinghui.tasks.design.QhSettingsChoiceGrid
import com.qinghui.tasks.design.QhSettingsIconTile
import com.qinghui.tasks.design.QhSettingsSurface
import com.qinghui.tasks.design.QhSwitch
import com.qinghui.tasks.design.QhIcons as Icons
import androidx.compose.material3.ExperimentalMaterial3Api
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

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun SettingsOptionsScreen(
    destination: SettingsDestination,
    settings: AppSettings,
    onBack: () -> Unit,
    onMainTabsChanged: (List<MainTabId>) -> Unit,
    onCompletedModeChanged: (CompletedTasksMode) -> Unit,
    onTrashRetentionChanged: (Int) -> Unit,
    onCalendarMaxTasksChanged: (Int) -> Unit,
    onCalendarTitleCharsChanged: (Int) -> Unit,
    onCalendarShowLunarChanged: (Boolean) -> Unit,
    onCalendarShowHolidaysChanged: (Boolean) -> Unit,
    onCalendarShowObservancesChanged: (Boolean) -> Unit,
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
                                CalendarSwitchRow(
                                    title = "农历与节气",
                                    description = "在日期下显示农历日期和二十四节气",
                                    checked = settings.calendarShowLunar,
                                    onCheckedChange = onCalendarShowLunarChanged,
                                )
                                CalendarSwitchRow(
                                    title = "节假日",
                                    description = "用节日名称替代农历，法定假期显示「休」，调休上班显示「班」",
                                    checked = settings.calendarShowHolidays,
                                    // Observances are a subset of holidays; disabling holidays clears them too.
                                    onCheckedChange = { enabled ->
                                        onCalendarShowHolidaysChanged(enabled)
                                        if (!enabled && settings.calendarShowObservances) {
                                            onCalendarShowObservancesChanged(false)
                                        }
                                    },
                                )
                                CalendarSwitchRow(
                                    title = "纪念日",
                                    description = "显示记者节、国家公祭日等纪念日",
                                    checked = settings.calendarShowObservances,
                                    onCheckedChange = onCalendarShowObservancesChanged,
                                    enabled = settings.calendarShowHolidays,
                                )
                                HorizontalDivider(Modifier.padding(vertical = 10.dp))
                                Text("每天最多任务", style = MaterialTheme.typography.titleSmall)
                                QhSettingsChoiceGrid(
                                    values = calendarTaskLimitRange.toList(),
                                    selected = settings.calendarDisplay.maxTasksPerDay,
                                    label = { "$it 项" },
                                    onSelect = onCalendarMaxTasksChanged,
                                    maxColumns = 4,
                                )
                                Spacer(Modifier.height(QhSpacing.md))
                                Text("标题最多字数", style = MaterialTheme.typography.titleSmall)
                                Spacer(Modifier.height(8.dp))
                                QhSettingsChoiceGrid(
                                    values = calendarTitleCharsOptions,
                                    selected = settings.calendarDisplay.maxTitleChars,
                                    label = { "$it 字" },
                                    onSelect = onCalendarTitleCharsChanged,
                                    maxColumns = 3,
                                )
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
                                        // At least one bottom tab must remain.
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
                    SettingsDestination.RecentlyDeletedOptions -> {
                        QhSettingsSurface {
                            Column(Modifier.padding(horizontal = 16.dp, vertical = 14.dp)) {
                                // Retention choices and copy are shared interaction rules.
                                Text(
                                    com.qinghui.tasks.interaction.QhInteractionRules.trashRetentionTitle,
                                    style = MaterialTheme.typography.titleSmall,
                                )
                                Spacer(Modifier.height(8.dp))
                                QhSettingsChoiceGrid(
                                    values = com.qinghui.tasks.interaction.QhInteractionRules.trashRetentionDays,
                                    selected = settings.trashRetentionDays,
                                    label = com.qinghui.tasks.interaction.QhInteractionRules::trashRetentionLabel,
                                    onSelect = onTrashRetentionChanged,
                                    maxColumns = 2,
                                )
                                Spacer(Modifier.height(QhSpacing.sm))
                                Text(
                                    com.qinghui.tasks.interaction.QhInteractionRules.trashRetentionDescription,
                                    color = MutedStrong,
                                    style = MaterialTheme.typography.bodySmall,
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
private fun CalendarSwitchRow(
    title: String,
    description: String,
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
    enabled: Boolean = true,
) {
    Row(
        modifier = Modifier.fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .clickable(enabled = enabled) { onCheckedChange(!checked) }
            .padding(vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text(
                title,
                color = if (enabled) Ink else Muted,
                style = MaterialTheme.typography.titleSmall,
            )
            Text(
                description,
                color = MutedStrong,
                style = MaterialTheme.typography.bodySmall,
            )
        }
        Spacer(Modifier.width(8.dp))
        QhSwitch(
            checked = checked,
            onCheckedChange = onCheckedChange,
            enabled = enabled,
        )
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
