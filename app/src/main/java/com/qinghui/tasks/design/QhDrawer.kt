// Drawer navigation content. Selection is derived from the active route/tab rather than local
// state, so returning from a child page highlights the real destination; hidden filters are
// removed here and in management.
// Counts are live task counts (repeat occurrences expanded for the upcoming window) and are
// shown only when positive. Section order follows the "drawer" appearance scene.
// Harmony counterpart: components/TaskDrawer.ets.
package com.qinghui.tasks.design

import com.qinghui.tasks.appearance.qhOrder
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhStyle
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.qinghui.tasks.Blue
import com.qinghui.tasks.BlueSoft
import com.qinghui.tasks.Ink
import com.qinghui.tasks.Line
import com.qinghui.tasks.Muted
import com.qinghui.tasks.TaskTab
import com.qinghui.tasks.SystemFilterKind
import com.qinghui.tasks.systemTaskFilters
import com.qinghui.tasks.customTaskFilterKey
import com.qinghui.tasks.icon
import com.qinghui.tasks.data.occurrencesFor
import com.qinghui.tasks.calendarTaskOverlaps
import com.qinghui.tasks.data.SavedTaskFilter
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.repeatOccurrences
import com.qinghui.tasks.data.supportsRepeatExpansion
import com.qinghui.tasks.ControlSurface
import com.qinghui.tasks.interaction.QhControlPolicy
import java.time.LocalDate

@Composable
internal fun QhDrawer(
    tasks: List<Task>,
    categories: List<TaskCategory>,
    projects: List<TaskProject>,
    selectedCategory: String,
    selectedProjectId: String,
    selectedTab: TaskTab,
    savedFilters: List<SavedTaskFilter>,
    activeFilterId: String,
    taskRoutesActive: Boolean,
    onNavigate: (TaskTab) -> Unit,
    onSelectCategory: (String) -> Unit,
    onSelectProject: (String) -> Unit,
    onSearch: () -> Unit,
    onManage: () -> Unit,
    onSelectFilter: (SavedTaskFilter) -> Unit,
    onShowCompleted: () -> Unit,
    onSettings: () -> Unit,
    onShowRecentlyDeleted: (() -> Unit)? = null,
    hiddenFilterKeys: Set<String> = emptySet(),
) {
    val today = Task.today()
    val todayDate = remember(today) { LocalDate.parse(today) }
    // Counts use active tasks only; abandoned/deleted rows never appear in the drawer.
    val activeTasks = remember(tasks) { tasks.filter { !it.deleted && !it.completed && !it.isAbandoned } }
    val inboxCount = activeTasks.count { it.projectId == "inbox" }
    val todayCount = activeTasks.count { it.scheduleDate.isNotBlank() && it.scheduleDate <= today }
    val upcomingStart = todayDate.plusDays(1)
    val upcomingEnd = todayDate.plusDays(7)
    // Expand repeat occurrences inside the upcoming window before counting overlaps.
    val upcomingCount = remember(tasks, upcomingStart, upcomingEnd) { tasks.filter { !it.completed && !it.deleted && !it.isAbandoned }.flatMap { task ->
        if (task.supportsRepeatExpansion()) task.repeatOccurrences(upcomingStart, upcomingEnd) else listOf(task)
    }.count { calendarTaskOverlaps(it, upcomingStart, upcomingEnd) } }
    val system = remember(categories, hiddenFilterKeys) { systemTaskFilters(categories).filterNot { it.key in hiddenFilterKeys } }
    val shortcuts = system.filter { it.shortcut }.sortedBy { it.kind == SystemFilterKind.All }
    val completedArchive = system.firstOrNull { it.kind == SystemFilterKind.Completed }
    val custom = remember(savedFilters, hiddenFilterKeys) { savedFilters.filterNot { customTaskFilterKey(it.id) in hiddenFilterKeys } }
    val customCounts = remember(tasks, custom, todayDate) {
        custom.associate { filter -> filter.id to tasks.sumOf { task ->
            filter.criteria.occurrencesFor(task, todayDate).count { filter.criteria.matches(it, todayDate) }
        } }
    }
    // Route-derived selection keeps the drawer and page in sync after returning from a child.
    val systemRouteActive = taskRoutesActive && activeFilterId.isEmpty()
    // Large fonts get wider/shorter tiles so two-line labels still fit.
    val largeFont = LocalDensity.current.fontScale >= QhControlPolicy.largeFontScale
    val shortcutWidth = if (largeFont) 104.dp else 68.dp
    val shortcutHeight = if (largeFont) 92.dp else 72.dp
    val order = qhOrder("drawer", listOf("views", "lists", "prefs"))
    val style = qhStyle(QhRole.Drawer)
    Column(Modifier.fillMaxSize().background(style.accent?.soft ?: com.qinghui.tasks.Surface)) {
        Column(
            Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 17.dp, vertical = 8.dp),
            verticalArrangement = Arrangement.spacedBy(style.space(7.dp)),
        ) {
            Row(Modifier.fillMaxWidth().padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                Box(
                    Modifier.size(44.dp).clip(RoundedCornerShape(QhRadius.input)).background(Blue),
                    contentAlignment = Alignment.Center,
                ) {
                    Text("清", color = Color.White, style = MaterialTheme.typography.titleLarge)
                }
                Spacer(Modifier.width(QhSpacing.sm))
                Column(Modifier.weight(1f)) {
                    Text("清辉清单", color = Ink, style = MaterialTheme.typography.titleLarge)
                }
                QhIconButton(onClick = onSearch, modifier = Modifier.size(QhControl.minTouch)) {
                    QhIcon(QhIcons.Filled.Search, contentDescription = "搜索任务", tint = Muted, size = 21.dp)
                }

            }
            for (slot in order) {
                when (slot) {
                    "views" -> {
                        if (shortcuts.isNotEmpty()) {
                            LazyRow(
                                modifier = Modifier.fillMaxWidth().height(shortcutHeight),
                                horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs),
                            ) {
                                items(shortcuts, key = { it.key }) { item ->
                                    val category = item.category
                                    if (category != null) {
                                        DrawerCategoryShortcut(category, systemRouteActive && selectedTab == TaskTab.Lists && selectedCategory == category.id,
                                            shortcutWidth) { onSelectCategory(category.id) }
                                    } else {
                                        val selected = systemRouteActive && selectedTab == TaskTab.Lists && selectedProjectId == "全部" && selectedCategory == "全部"
                                        Surface(
                                            modifier = Modifier.width(shortcutWidth).fillMaxHeight().clip(RoundedCornerShape(QhRadius.input))
                                                .clickable { onNavigate(TaskTab.Lists) },
                                            color = if (selected) BlueSoft else ControlSurface,
                                            shape = RoundedCornerShape(QhRadius.input),
                                        ) {
                                            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
                                                QhIcon(item.kind.icon, contentDescription = null, tint = Blue, size = 21.dp)
                                                Spacer(Modifier.height(QhSpacing.xxs))
                                                Text(item.title, color = Ink, style = MaterialTheme.typography.labelSmall, maxLines = 2, textAlign = TextAlign.Center)
                                            }
                                        }
                                    }
                                }
                            }
                            QhHorizontalDivider(Modifier.padding(vertical = 6.dp), color = Line)
                        }
                        system.forEach { item ->
                            val tab = when (item.kind) {
                                SystemFilterKind.Inbox -> TaskTab.Inbox
                                SystemFilterKind.Today -> TaskTab.Today
                                SystemFilterKind.Upcoming -> TaskTab.Upcoming
                                else -> return@forEach
                            }
                            val count = when (tab) {
                                TaskTab.Today -> todayCount
                                TaskTab.Upcoming -> upcomingCount
                                else -> inboxCount
                            }
                            DrawerRouteItem(item.title, item.kind.icon, systemRouteActive && selectedTab == tab,
                                onClick = { if (tab == TaskTab.Inbox) onSelectProject("inbox") else onNavigate(tab) },
                                count = count, modifier = Modifier.testTag("drawer-route-${item.title}"))
                        }
                        QhHorizontalDivider(Modifier.padding(vertical = 6.dp), color = Line)
                    }
                    "lists" -> {
                        if (custom.isNotEmpty()) {
                            DrawerSectionLabel("我的筛选器")
                            custom.forEach { filter ->
                                DrawerRouteItem(
                                    label = filter.name,
                                    icon = QhIcons.Filled.FilterAlt,
                                    selected = activeFilterId == filter.id && taskRoutesActive,
                                    onClick = { onSelectFilter(filter) },
                                    count = customCounts[filter.id],
                                )
                            }
                            QhHorizontalDivider(Modifier.padding(vertical = 6.dp), color = Line)
                        }
                        val visibleLists = projects.filter { it.id != "inbox" && !it.archived }
                        if (visibleLists.isNotEmpty()) {
                            DrawerSectionLabel("我的清单")
                            visibleLists.forEach { project ->
                                DrawerProjectItem(
                                    project = project,
                                    selected = systemRouteActive && selectedProjectId == project.id,
                                    count = activeTasks.count { it.projectId == project.id },
                                ) {
                                    onSelectProject(project.id)
                                }
                            }
                        }
                    }
                    "prefs" -> {
                        if (completedArchive != null || onShowRecentlyDeleted != null) {
                            DrawerSectionLabel("历史记录")
                            if (completedArchive != null) DrawerRouteItem(
                                completedArchive.title, completedArchive.kind.icon, selected = false,
                                onClick = onShowCompleted, count = tasks.count { it.completed && !it.deleted },
                                modifier = Modifier.testTag("drawer-route-已完成"),
                            )
                            if (onShowRecentlyDeleted != null) DrawerRouteItem(
                                "最近删除", QhIcons.Filled.DeleteOutline, selected = false,
                                onClick = onShowRecentlyDeleted, modifier = Modifier.testTag("drawer-route-最近删除"),
                            )
                            QhHorizontalDivider(Modifier.padding(vertical = 6.dp), color = Line)
                        }
                        DrawerRouteItem(
                            "设置", QhIcons.Filled.Settings, selected = false, onClick = onSettings,
                            modifier = Modifier.testTag("drawer-route-设置"),
                        )
                        DrawerRouteItem(
                            "管理", QhIcons.Filled.Tune, selected = false, onClick = onManage,
                            modifier = Modifier.testTag("drawer-route-管理"),
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun DrawerSectionLabel(label: String) {
    Text(label, color = Muted, style = MaterialTheme.typography.labelMedium,
        modifier = Modifier.padding(start = 11.dp, top = 2.dp))
}

@Composable
private fun DrawerCategoryShortcut(
    category: TaskCategory,
    selected: Boolean,
    width: Dp,
    onClick: () -> Unit,
) {
    val color = runCatching { Color(android.graphics.Color.parseColor(category.color)) }.getOrDefault(Blue)
    Surface(
        modifier = Modifier.width(width).fillMaxHeight().clip(RoundedCornerShape(QhRadius.input)).clickable(onClick = onClick),
        color = if (selected) color.copy(alpha = 0.13f) else ControlSurface,
        shape = RoundedCornerShape(QhRadius.input),
    ) {
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
            Text(category.icon.ifBlank { "•" }, color = color, fontSize = 24.sp, maxLines = 1)
            Spacer(Modifier.height(QhSpacing.xxs))
            Text(
                category.name,
                color = if (selected) color else Ink,
                style = MaterialTheme.typography.labelSmall,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
                textAlign = TextAlign.Center,
            )
        }
    }
}

@Composable
private fun DrawerRouteItem(
    label: String,
    icon: ImageVector,
    selected: Boolean,
    onClick: () -> Unit,
    count: Int? = null,
    modifier: Modifier = Modifier,
) {
    Row(
        modifier.fillMaxWidth().heightIn(min = QhControl.minTouch)
            .clip(qhStyle(QhRole.Row).shape(QhRadius.md))
            .background(if (selected) Blue.copy(alpha = 0.11f) else Color.Transparent)
            .clickable(onClick = onClick)
            .padding(horizontal = 13.dp, vertical = 11.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        QhIcon(icon, contentDescription = null, tint = if (selected) Blue else Muted, size = QhIconSize.md)
        Text(
            label,
            modifier = Modifier.weight(1f),
            color = if (selected) Blue else Ink,
            fontSize = 14.sp,
            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
        )
        if (count != null && count > 0) Text(count.toString(), color = Muted, fontSize = 12.sp)
    }
}

@Composable
private fun DrawerProjectItem(project: TaskProject, selected: Boolean, count: Int, onClick: () -> Unit) {
    val color = runCatching { Color(android.graphics.Color.parseColor(project.color)) }.getOrDefault(Blue)
    Row(
        Modifier.fillMaxWidth().heightIn(min = QhControl.minTouch)
            .clip(qhStyle(QhRole.Row).shape(QhRadius.md))
            .background(if (selected) color.copy(alpha = 0.10f) else Color.Transparent)
            .clickable(onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 11.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Box(Modifier.size(9.dp).clip(CircleShape).background(color))
        Text(
            project.name,
            modifier = Modifier.weight(1f),
            color = if (selected) color else Ink,
            fontSize = 14.sp,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        if (count > 0) Text(count.toString(), color = Muted, fontSize = 12.sp)
    }
}
