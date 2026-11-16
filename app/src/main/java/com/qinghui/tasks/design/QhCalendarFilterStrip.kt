package com.qinghui.tasks.design

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.Blue
import com.qinghui.tasks.Surface
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.projectDisplayName
import java.util.Locale

@Composable
internal fun QhCalendarFilterStrip(
    categories: List<TaskCategory>,
    projects: List<TaskProject>,
    selectedCategoryIds: Set<String>,
    selectedProjectId: String,
    selectedTagId: String,
    onToggleCategory: (String) -> Unit,
    onClearCategories: () -> Unit,
    onSelectProject: (String) -> Unit,
    onSelectTag: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    var projectMenuExpanded by rememberSaveable { mutableStateOf(false) }
    var tagMenuExpanded by rememberSaveable { mutableStateOf(false) }
    val tagProjects = remember(projects, selectedProjectId) {
        if (selectedProjectId == "全部") projects else projects.filter { it.id == selectedProjectId }
    }
    val tagOptions = remember(tagProjects) {
        tagProjects.flatMap { it.tags }
            .distinctBy { it.id }
            .sortedBy { it.name.lowercase(Locale.ROOT) }
    }
    val selectedProject = projects.firstOrNull { it.id == selectedProjectId }
    val selectedTag = tagOptions.firstOrNull { it.id == selectedTagId }

    LazyRow(
        modifier = modifier.fillMaxWidth().background(Surface).testTag("calendar-filter-strip"),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 13.dp, vertical = 5.dp),
        horizontalArrangement = Arrangement.spacedBy(7.dp),
    ) {
        item {
            QhChip(
                label = "全部来源",
                selected = selectedCategoryIds.isEmpty(),
                onClick = onClearCategories,
                modifier = Modifier.testTag("calendar-filter-all"),
            )
        }
        items(categories, key = { it.id }) { category ->
            QhChip(
                label = category.name,
                selected = category.id in selectedCategoryIds,
                onClick = { onToggleCategory(category.id) },
                modifier = Modifier.testTag("calendar-filter-category-${category.id}"),
            )
        }
        item {
            Box {
                QhChip(
                    label = selectedProject?.let(::projectDisplayName) ?: "全部清单",
                    selected = selectedProjectId != "全部",
                    onClick = { projectMenuExpanded = true },
                    modifier = Modifier.testTag("calendar-filter-project"),
                )
                QhDropdownMenu(
                    expanded = projectMenuExpanded,
                    onDismissRequest = { projectMenuExpanded = false },
                    modifier = Modifier.heightIn(max = 360.dp),
                ) {
                    QhDropdownMenuItem(
                        text = { Text("全部清单") },
                        onClick = {
                            onSelectProject("全部")
                            projectMenuExpanded = false
                        },
                    )
                    projects.filterNot { it.archived }.forEach { project ->
                        QhDropdownMenuItem(
                            text = {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Text(projectDisplayName(project), modifier = Modifier.weight(1f))
                                    if (selectedProjectId == project.id) {
                                        QhIcon(
                                            QhIcons.Filled.Check,
                                            contentDescription = null,
                                            tint = Blue,
                                            modifier = Modifier.size(16.dp),
                                        )
                                    }
                                }
                            },
                            onClick = {
                                onSelectProject(project.id)
                                projectMenuExpanded = false
                            },
                        )
                    }
                }
            }
        }
        if (tagOptions.isNotEmpty()) {
            item {
                Box {
                    QhChip(
                        label = selectedTag?.let { "#${it.name}" } ?: "全部标签",
                        selected = selectedTagId != "全部",
                        onClick = { tagMenuExpanded = true },
                        modifier = Modifier.testTag("calendar-filter-tag"),
                    )
                    QhDropdownMenu(
                        expanded = tagMenuExpanded,
                        onDismissRequest = { tagMenuExpanded = false },
                        modifier = Modifier.heightIn(max = 360.dp),
                    ) {
                        QhDropdownMenuItem(
                            text = { Text("全部标签") },
                            onClick = {
                                onSelectTag("全部")
                                tagMenuExpanded = false
                            },
                        )
                        tagOptions.forEach { tag ->
                            QhDropdownMenuItem(
                                text = {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Text("#${tag.name}", modifier = Modifier.weight(1f))
                                        if (selectedTagId == tag.id) {
                                            QhIcon(
                                                QhIcons.Filled.Check,
                                                contentDescription = null,
                                                tint = Blue,
                                                modifier = Modifier.size(16.dp),
                                            )
                                        }
                                    }
                                },
                                onClick = {
                                    onSelectTag(tag.id)
                                    tagMenuExpanded = false
                                },
                            )
                        }
                    }
                }
            }
        }
    }
}
