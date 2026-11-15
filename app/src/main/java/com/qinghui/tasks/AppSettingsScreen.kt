package com.qinghui.tasks

import android.os.Build
import androidx.activity.compose.BackHandler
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
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.ArrowDownward
import androidx.compose.material.icons.filled.ArrowUpward
import androidx.compose.material.icons.filled.CalendarMonth
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.CloudSync
import androidx.compose.material.icons.filled.DarkMode
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.filled.LightMode
import androidx.compose.material.icons.filled.Palette
import androidx.compose.material.icons.filled.Remove
import androidx.compose.material.icons.filled.SettingsSuggest
import androidx.compose.material.icons.filled.SystemUpdate
import androidx.compose.material.icons.filled.TaskAlt
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
internal fun AppSettingsScreen(
    settings: AppSettings,
    onBack: () -> Unit,
    onThemeModeChanged: (ThemeMode) -> Unit,
    onPaletteChanged: (ThemePalette) -> Unit,
    onTextSizeChanged: (AppTextSize) -> Unit,
    onDynamicColorChanged: (Boolean) -> Unit,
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
    BackHandler(onBack = onBack)
    Scaffold(
        containerColor = MaterialTheme.colorScheme.background,
        topBar = {
            TopAppBar(
                title = {
                    Text("设置", fontWeight = FontWeight.Bold)
                },
                navigationIcon = {
                    IconButton(onClick = onBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "返回")
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(
                    containerColor = MaterialTheme.colorScheme.surface,
                ),
            )
        },
    ) { innerPadding ->
        LazyColumn(
            modifier = Modifier.fillMaxSize().padding(innerPadding),
            contentPadding = androidx.compose.foundation.layout.PaddingValues(
                start = 16.dp,
                end = 16.dp,
                top = 8.dp,
                bottom = 32.dp,
            ),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            item {
                SettingsSectionTitle("外观")
                SettingsSurface {
                    Column(Modifier.padding(horizontal = 16.dp, vertical = 14.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            SettingsIcon(Icons.Filled.DarkMode)
                            Spacer(Modifier.width(12.dp))
                            Column(Modifier.weight(1f)) {
                                Text("主题模式", style = MaterialTheme.typography.titleSmall)
                                Text(
                                    "跟随系统时会自动切换浅色和深色",
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    style = MaterialTheme.typography.bodySmall,
                                )
                            }
                        }
                        Spacer(Modifier.height(10.dp))
                        FlowRow(
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                            verticalArrangement = Arrangement.spacedBy(4.dp),
                        ) {
                            ThemeMode.entries.forEach { mode ->
                                FilterChip(
                                    selected = settings.themeMode == mode,
                                    onClick = { onThemeModeChanged(mode) },
                                    label = { Text(mode.title) },
                                    colors = settingsFilterChipColors(),
                                    leadingIcon = if (settings.themeMode == mode) {
                                        { Icon(Icons.Filled.Check, contentDescription = null, modifier = Modifier.size(16.dp)) }
                                    } else {
                                        null
                                    },
                                )
                            }
                        }
                        HorizontalDivider(Modifier.padding(vertical = 14.dp))
                        Text("字体大小", style = MaterialTheme.typography.titleSmall)
                        Text(
                            "应用内字号会与 Android 系统字体缩放叠加",
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            style = MaterialTheme.typography.bodySmall,
                        )
                        Spacer(Modifier.height(8.dp))
                        FlowRow(
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                            verticalArrangement = Arrangement.spacedBy(4.dp),
                        ) {
                            AppTextSize.entries.forEach { textSize ->
                                FilterChip(
                                    selected = settings.textSize == textSize,
                                    onClick = { onTextSizeChanged(textSize) },
                                    label = { Text(textSize.title) },
                                    colors = settingsFilterChipColors(),
                                )
                            }
                        }
                        HorizontalDivider(Modifier.padding(vertical = 14.dp))
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            SettingsIcon(Icons.Filled.Palette)
                            Spacer(Modifier.width(12.dp))
                            Column(Modifier.weight(1f)) {
                                Text("品牌配色", style = MaterialTheme.typography.titleSmall)
                                Text(
                                    if (settings.dynamicColor) {
                                        "动态取色已开启；选择品牌配色会关闭动态取色"
                                    } else {
                                        "主色会应用到导航、按钮和选中状态"
                                    },
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    style = MaterialTheme.typography.bodySmall,
                                )
                            }
                        }
                        Spacer(Modifier.height(10.dp))
                        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            ThemePalette.entries.forEach { palette ->
                                PaletteChoice(
                                    palette = palette,
                                    selected = settings.themePalette == palette,
                                    onClick = { onPaletteChanged(palette) },
                                )
                            }
                        }
                        HorizontalDivider(Modifier.padding(vertical = 14.dp))
                        SettingsSwitchRow(
                            icon = Icons.Filled.SystemUpdate,
                            title = "动态取色",
                            description = if (Build.VERSION.SDK_INT >= 31) {
                                "使用 Android 系统壁纸配色；关闭时使用清辉品牌配色"
                            } else {
                                "需要 Android 12 或更高版本"
                            },
                            checked = settings.dynamicColor,
                            enabled = Build.VERSION.SDK_INT >= 31,
                            onCheckedChange = onDynamicColorChanged,
                        )
                    }
                }
            }

            item {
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
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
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
                                    colors = settingsFilterChipColors(),
                                )
                            }
                        }
                        HorizontalDivider(Modifier.padding(vertical = 14.dp))
                        Text("标题最多字数", style = MaterialTheme.typography.titleSmall)
                        Text(
                            "超出后直接截断，完整标题仍会保存在任务里",
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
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
                                    colors = settingsFilterChipColors(),
                                )
                            }
                        }
                        HorizontalDivider(Modifier.padding(vertical = 14.dp))
                        Text("月视图任务字号", style = MaterialTheme.typography.titleSmall)
                        Text(
                            "只影响月历任务条，字号会与系统字体缩放叠加",
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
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
                                    colors = settingsFilterChipColors(),
                                )
                            }
                        }
                    }
                }
            }

            item {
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
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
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
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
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
                                    Icon(Icons.Filled.Add, contentDescription = null, tint = MaterialTheme.colorScheme.primary)
                                    Spacer(Modifier.width(10.dp))
                                    Text(tab.title, modifier = Modifier.weight(1f))
                                    Text(
                                        "添加",
                                        color = MaterialTheme.colorScheme.primary,
                                        style = MaterialTheme.typography.labelLarge,
                                    )
                                }
                            }
                        }
                    }
                }
            }

            item {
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
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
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

            item {
                SettingsSectionTitle("数据与服务")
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
                            description = "版本 0.11.0 · 本地优先的个人任务与日程",
                            onClick = onOpenAbout,
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun SettingsSectionTitle(title: String) {
    Text(
        title,
        modifier = Modifier.padding(start = 4.dp, top = 12.dp, bottom = 7.dp),
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        style = MaterialTheme.typography.labelLarge,
    )
}

@Composable
private fun settingsFilterChipColors() = FilterChipDefaults.filterChipColors(
    selectedContainerColor = MaterialTheme.colorScheme.primaryContainer,
    selectedLabelColor = MaterialTheme.colorScheme.primary,
    selectedLeadingIconColor = MaterialTheme.colorScheme.primary,
)

@Composable
private fun SettingsSurface(content: @Composable () -> Unit) {
    Surface(
        modifier = Modifier.fillMaxWidth(),
        color = MaterialTheme.colorScheme.surface,
        shape = RoundedCornerShape(18.dp),
        tonalElevation = 0.dp,
        content = content,
    )
}

@Composable
private fun SettingsIcon(icon: ImageVector) {
    Box(
        Modifier.size(34.dp).clip(RoundedCornerShape(11.dp))
            .background(MaterialTheme.colorScheme.primaryContainer),
        contentAlignment = Alignment.Center,
    ) {
        Icon(icon, contentDescription = null, tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(19.dp))
    }
}

@Composable
private fun PaletteChoice(
    palette: ThemePalette,
    selected: Boolean,
    onClick: () -> Unit,
) {
    val color = when (palette) {
        ThemePalette.Qinghui -> Color(0xFF4D6EF5)
        ThemePalette.Ocean -> Color(0xFF0F7C83)
        ThemePalette.Amber -> Color(0xFFB86A18)
        ThemePalette.Rose -> Color(0xFFC65567)
    }
    Column(
        modifier = Modifier.width(66.dp)
            .clip(RoundedCornerShape(12.dp))
            .clickable(onClick = onClick)
            .padding(vertical = 6.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Box(
            Modifier.size(30.dp).clip(CircleShape).background(color),
            contentAlignment = Alignment.Center,
        ) {
            if (selected) {
                Icon(Icons.Filled.Check, contentDescription = null, tint = Color.White, modifier = Modifier.size(17.dp))
            }
        }
        Spacer(Modifier.height(4.dp))
        Text(
            palette.title,
            color = if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
            fontSize = 11.sp,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

@Composable
private fun SettingsSwitchRow(
    icon: ImageVector,
    title: String,
    description: String,
    checked: Boolean,
    enabled: Boolean,
    onCheckedChange: (Boolean) -> Unit,
) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        SettingsIcon(icon)
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.titleSmall)
            Text(
                description,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                style = MaterialTheme.typography.bodySmall,
            )
        }
        Spacer(Modifier.width(10.dp))
        Switch(
            checked = checked,
            enabled = enabled,
            onCheckedChange = onCheckedChange,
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
                .background(MaterialTheme.colorScheme.primaryContainer),
            contentAlignment = Alignment.Center,
        ) {
            Text("${index + 1}", color = MaterialTheme.colorScheme.primary, fontSize = 11.sp, fontWeight = FontWeight.Bold)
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
private fun SettingsActionRow(
    icon: ImageVector,
    title: String,
    description: String,
    onClick: () -> Unit,
) {
    Row(
        modifier = Modifier.fillMaxWidth().clickable(onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        SettingsIcon(icon)
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.titleSmall)
            Text(
                description,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                style = MaterialTheme.typography.bodySmall,
            )
        }
        Icon(
            Icons.Filled.ChevronRight,
            contentDescription = null,
            tint = MaterialTheme.colorScheme.onSurfaceVariant,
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
