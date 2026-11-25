package com.qinghui.tasks

import androidx.compose.foundation.background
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
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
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
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.SubcomposeLayout
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.design.QhButton
import com.qinghui.tasks.design.QhChip
import com.qinghui.tasks.design.QhHorizontalDivider
import com.qinghui.tasks.design.QhIcon
import com.qinghui.tasks.design.QhIconButton
import com.qinghui.tasks.design.QhIcons
import com.qinghui.tasks.design.QhTextButton
import java.util.Locale
import kotlin.math.roundToInt

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun CalendarFilterSheet(
    categories: List<TaskCategory>,
    projects: List<TaskProject>,
    selectedCategoryIds: Set<String>,
    selectedProjectId: String,
    selectedTagId: String,
    onDismiss: () -> Unit,
    onApply: (Set<String>, String, String) -> Unit,
) {
    var categoryIds by remember(selectedCategoryIds) { mutableStateOf(selectedCategoryIds) }
    var projectId by remember(selectedProjectId) { mutableStateOf(selectedProjectId) }
    var tagId by remember(selectedTagId) { mutableStateOf(selectedTagId) }
    val tagProjects = remember(projects, projectId) {
        if (projectId == "全部") projects else projects.filter { it.id == projectId }
    }
    val tagOptions = remember(tagProjects) {
        tagProjects.flatMap { it.tags }
            .distinctBy { it.id }
            .sortedBy { it.name.lowercase(Locale.ROOT) }
    }
    LaunchedEffect(tagOptions) {
        if (tagId != "全部" && tagOptions.none { it.id == tagId }) tagId = "全部"
    }

    fun clearAll() {
        categoryIds = emptySet()
        projectId = "全部"
        tagId = "全部"
    }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        Box(
            Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.28f)),
            contentAlignment = Alignment.BottomCenter,
        ) {
            Surface(
                modifier = Modifier.fillMaxWidth().imePadding().testTag("calendar-filter-sheet"),
                shape = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp),
                color = themeTintedSurface(0.5f),
                tonalElevation = 0.dp,
            ) {
                SubcomposeLayout(Modifier.fillMaxWidth()) { constraints ->
                    val width = constraints.maxWidth
                    val maxSheetHeight = (constraints.maxHeight * 0.84f).roundToInt()
                    val header = subcompose("header") {
                        val closeFocus = remember { FocusRequester() }
                        LaunchedEffect(Unit) { closeFocus.requestFocus() }
                        Column(Modifier.fillMaxWidth()) {
                            Box(
                                Modifier.fillMaxWidth().padding(top = 8.dp, bottom = 2.dp),
                                contentAlignment = Alignment.Center,
                            ) {
                                Box(
                                    Modifier.width(36.dp).height(4.dp)
                                        .background(Line, RoundedCornerShape(2.dp)),
                                )
                            }
                            Row(
                                Modifier.fillMaxWidth()
                                    .padding(start = 20.dp, end = 8.dp, top = 2.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Text(
                                    "筛选",
                                    modifier = Modifier.weight(1f),
                                    color = Ink,
                                    style = MaterialTheme.typography.titleLarge,
                                )
                                QhIconButton(
                                    onClick = onDismiss,
                                    modifier = Modifier.focusRequester(closeFocus).focusProperties { canFocus = true },
                                ) {
                                    QhIcon(
                                        QhIcons.Filled.Close,
                                        contentDescription = "关闭筛选",
                                        tint = MutedStrong,
                                    )
                                }
                            }
                            QhHorizontalDivider(color = Line)
                        }
                    }.first().measure(Constraints(maxWidth = width))
                    val footer = subcompose("footer") {
                        Column(Modifier.fillMaxWidth()) {
                            QhHorizontalDivider(color = Line)
                            Row(
                                Modifier.fillMaxWidth()
                                    .padding(horizontal = 12.dp, vertical = 8.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(4.dp),
                            ) {
                                QhTextButton(
                                    onClick = ::clearAll,
                                    modifier = Modifier.testTag("calendar-filter-clear"),
                                ) {
                                    Text("清除筛选")
                                }
                                Spacer(Modifier.weight(1f))
                                QhButton(
                                    onClick = { onApply(categoryIds, projectId, tagId) },
                                    modifier = Modifier.testTag("calendar-filter-apply"),
                                ) {
                                    Text("应用")
                                }
                            }
                        }
                    }.first().measure(Constraints(maxWidth = width))
                    val maxBodyHeight = (maxSheetHeight - header.height - footer.height)
                        .coerceAtLeast(0)
                    val body = subcompose("body") {
                        Column(
                            Modifier.fillMaxWidth().verticalScroll(rememberScrollState())
                                .padding(horizontal = 20.dp, vertical = 12.dp),
                            verticalArrangement = Arrangement.spacedBy(16.dp),
                        ) {
                            CalendarFilterSection("来源/分类") {
                                CalendarFilterChip(
                                    label = "全部来源",
                                    selected = categoryIds.isEmpty(),
                                    onClick = { categoryIds = emptySet() },
                                    modifier = Modifier.testTag("calendar-filter-all"),
                                )
                                categories.forEach { category ->
                                    CalendarFilterChip(
                                        label = category.name,
                                        selected = category.id in categoryIds,
                                        onClick = {
                                            val next = if (category.id in categoryIds) {
                                                categoryIds - category.id
                                            } else {
                                                categoryIds + category.id
                                            }
                                            categoryIds = if (
                                                categories.isNotEmpty() &&
                                                next.containsAll(categories.map(TaskCategory::id))
                                            ) {
                                                emptySet()
                                            } else {
                                                next
                                            }
                                        },
                                        modifier = Modifier.testTag("calendar-filter-category-${category.id}"),
                                    )
                                }
                            }
                            CalendarFilterSection("清单") {
                                CalendarFilterChip(
                                    label = "全部清单",
                                    selected = projectId == "全部",
                                    onClick = {
                                        projectId = "全部"
                                        tagId = "全部"
                                    },
                                    modifier = Modifier.testTag("calendar-filter-project-all"),
                                )
                                projects.filterNot { it.archived }.forEach { project ->
                                    CalendarFilterChip(
                                        label = projectDisplayName(project),
                                        selected = projectId == project.id,
                                        onClick = {
                                            projectId = project.id
                                            if (tagId != "全部" && project.tags.none { it.id == tagId }) {
                                                tagId = "全部"
                                            }
                                        },
                                        modifier = Modifier.testTag("calendar-filter-project-${project.id}"),
                                    )
                                }
                            }
                            CalendarFilterSection("标签") {
                                CalendarFilterChip(
                                    label = "全部标签",
                                    selected = tagId == "全部",
                                    onClick = { tagId = "全部" },
                                    modifier = Modifier.testTag("calendar-filter-tag-all"),
                                )
                                tagOptions.forEach { tag ->
                                    CalendarFilterChip(
                                        label = "#${tag.name}",
                                        selected = tagId == tag.id,
                                        onClick = { tagId = tag.id },
                                        modifier = Modifier.testTag("calendar-filter-tag-${tag.id}"),
                                    )
                                }
                                if (tagOptions.isEmpty()) {
                                    Text(
                                        "当前清单暂无标签",
                                        color = MutedStrong,
                                        style = MaterialTheme.typography.bodySmall,
                                    )
                                }
                            }
                        }
                    }.first().measure(Constraints(maxWidth = width, maxHeight = maxBodyHeight))
                    val sheetHeight = (header.height + body.height + footer.height)
                        .coerceAtMost(maxSheetHeight)
                    layout(width, sheetHeight) {
                        header.placeRelative(0, 0)
                        body.placeRelative(0, header.height)
                        footer.placeRelative(0, sheetHeight - footer.height)
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun CalendarFilterSection(title: String, content: @Composable () -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(7.dp)) {
        Text(title, color = MutedStrong, style = MaterialTheme.typography.labelLarge)
        FlowRow(
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            content()
        }
    }
}

@Composable
private fun CalendarFilterChip(
    label: String,
    selected: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    QhChip(
        label = label,
        selected = selected,
        onClick = onClick,
        modifier = modifier,
    )
}
