package com.qinghui.tasks

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface as MaterialSurface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.LayoutDirection
import com.qinghui.tasks.data.ProjectTag
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskFilterCriteria
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.isExternalCalendarTask
import com.qinghui.tasks.design.QhBorder
import com.qinghui.tasks.design.QhChip
import com.qinghui.tasks.design.QhChipVariant
import com.qinghui.tasks.design.QhIcon
import com.qinghui.tasks.design.QhIconSize
import com.qinghui.tasks.design.QhIcons
import com.qinghui.tasks.design.QhRadius
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.QhTextButton
import com.qinghui.tasks.design.qhControlOutline
import com.qinghui.tasks.design.qhReadableContentColor
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import java.time.LocalDate

internal data class SearchOrigin(
    val section: MainSection,
    val tab: TaskTab,
    val criteria: TaskFilterCriteria,
    val folderId: String,
    val filterId: String,
)

@Stable
internal class GlobalTaskSearchState(val listState: LazyListState) {
    var allLists by mutableStateOf(true)
    var origin by mutableStateOf<SearchOrigin?>(null)
    var calendarRange: Pair<LocalDate, LocalDate>? = null
    private var keyword = ""

    fun updateKeyword(value: String) {
        if (keyword != value) {
            keyword = value
            listState.requestScrollToItem(0)
        }
    }

    fun close() {
        allLists = true
        origin = null
        calendarRange = null
        keyword = ""
        listState.requestScrollToItem(0)
    }
}

@Composable
internal fun rememberGlobalTaskSearch(generation: Long): GlobalTaskSearchState =
    key(generation) {
        val listState = rememberLazyListState()
        remember(listState) { GlobalTaskSearchState(listState) }
    }

internal data class GlobalTaskSearchResults(
    val tasks: List<Task> = emptyList(),
    val projects: List<TaskProject> = emptyList(),
    val tags: List<Pair<TaskProject, ProjectTag>> = emptyList(),
)

internal fun searchTasksAndOrganization(
    query: String,
    tasks: List<Task>,
    projects: List<TaskProject>,
    statuses: List<TaskKanbanStatus>,
): GlobalTaskSearchResults {
    val keyword = query.trim().takeIf(String::isNotEmpty) ?: return GlobalTaskSearchResults()
    val projectsById = projects.associateBy { it.id }
    val tagNames = projects.associate { project -> project.id to project.tags.associate { it.id to it.name } }
    val statusNames = (projectsById.keys + tasks.map { it.projectId }).associateWith { id ->
        statusesForProject(statuses, id).associate { it.id to it.name }
    }
    fun String.matches() = contains(keyword, ignoreCase = true)
    return GlobalTaskSearchResults(
        tasks = tasks.filter { task ->
            !task.deleted && !isExternalCalendarTask(task) &&
                (task.title.matches() || task.note.matches() || task.url.matches() ||
                    task.checklistItems.any { it.title.matches() } ||
                    task.tagIds.any { tagNames[task.projectId]?.get(it)?.matches() == true } ||
                    statusNames[task.projectId]?.get(task.kanbanStatus)?.matches() == true)
        }.sortedWith(compareBy<Task> { it.completed }.thenByDescending { it.updatedAt }),
        projects = projectsById.values.filter { projectDisplayName(it).matches() },
        tags = projects.flatMap { project -> project.tags.filter { it.name.matches() }.map { project to it } },
    )
}

@Composable
internal fun SearchScopeControl(allLists: Boolean, adjacent: Color = Surface, onChange: (Boolean) -> Unit) {
    Row(
        Modifier.fillMaxWidth()
            .padding(horizontal = QhSpacing.md, vertical = QhSpacing.xs)
            .height(IntrinsicSize.Min)
            .selectableGroup(),
        horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs),
    ) {
        QhChip(
            label = "当前范围",
            selected = !allLists,
            onClick = { onChange(false) },
            modifier = Modifier.weight(1f).fillMaxHeight(),
            variant = QhChipVariant.SingleChoice,
            adjacent = adjacent,
        )
        QhChip(
            label = "全部清单",
            selected = allLists,
            onClick = { onChange(true) },
            modifier = Modifier.weight(1f).fillMaxHeight(),
            variant = QhChipVariant.SingleChoice,
            adjacent = adjacent,
        )
    }
}

@Composable
internal fun GlobalTaskSearchScreen(
    state: GlobalTaskSearchState,
    query: String,
    tasks: List<Task>,
    projects: List<TaskProject>,
    statuses: List<TaskKanbanStatus>,
    onQuery: (String) -> Unit,
    onBack: () -> Unit,
    onTask: (Task) -> Unit,
    onProject: (TaskProject, ProjectTag?) -> Unit,
) {
    val keyword = query.trim()
    var result by remember(keyword, tasks, projects, statuses) {
        mutableStateOf<GlobalTaskSearchResults?>(null)
    }
    LaunchedEffect(keyword, tasks, projects, statuses) {
        if (keyword.isNotEmpty()) {
            delay(130)
            result = withContext(Dispatchers.Default) {
                searchTasksAndOrganization(keyword, tasks, projects, statuses)
            }
        }
    }
    val projectsById = remember(projects) { projects.associateBy { it.id } }
    val resultBorder = BorderStroke(QhBorder.hairline, qhControlOutline(Surface, Canvas))
    Column(Modifier.fillMaxSize().blockPlanningPageBackground().background(Canvas).navigationBarsPadding().imePadding()) {
        PlanningTopBar("搜索", onBack)
        HeaderSearchField(query, onQuery, autoFocus = query.isBlank())
        SearchScopeControl(allLists = state.allLists, adjacent = Canvas, onChange = { state.allLists = it })
        val current = result
        when {
            query.isBlank() -> SearchMessage("输入任务、清单或标签名称")
            current == null -> SearchMessage("正在查找…")
            current.tasks.isEmpty() && current.projects.isEmpty() && current.tags.isEmpty() ->
                SearchMessage("没有找到结果")
            else -> LazyColumn(
                state = state.listState,
                contentPadding = PaddingValues(horizontal = QhSpacing.md, vertical = QhSpacing.xs),
                verticalArrangement = Arrangement.spacedBy(QhSpacing.xs),
                modifier = Modifier.weight(1f).fillMaxWidth().testTag("global-search-results"),
            ) {
                if (current.tasks.isNotEmpty()) {
                    item("tasks") { SearchHeading("任务") }
                    items(current.tasks, key = { "task:${it.id}" }, contentType = { "result" }) { task ->
                        SearchResultRow(
                            title = task.title,
                            subtitle = projectsById[task.projectId]?.let(::projectDisplayName) ?: "未知清单",
                            tag = "search-task-${task.id}",
                            border = resultBorder,
                        ) { onTask(task) }
                    }
                }
                if (current.projects.isNotEmpty()) {
                    item("lists") { SearchHeading("清单") }
                    items(current.projects, key = { "project:${it.id}" }, contentType = { "result" }) { project ->
                        SearchResultRow(
                            title = projectDisplayName(project),
                            subtitle = if (project.archived) "已归档" else "",
                            tag = "search-project-${project.id}",
                            border = resultBorder,
                        ) { onProject(project, null) }
                    }
                }
                if (current.tags.isNotEmpty()) {
                    item("tags") { SearchHeading("标签") }
                    items(current.tags, key = { (project, tag) -> "tag:${project.id}:${tag.id}" }, contentType = { "result" }) { (project, tag) ->
                        SearchResultRow(
                            title = "#${tag.name}",
                            subtitle = projectDisplayName(project),
                            tag = "search-tag-${project.id}-${tag.id}",
                            border = resultBorder,
                        ) { onProject(project, tag) }
                    }
                }
            }
        }
    }
}

@Composable
private fun SearchHeading(title: String) {
    Text(
        title,
        modifier = Modifier.padding(top = QhSpacing.xs).semantics { heading() },
        color = Ink,
        style = MaterialTheme.typography.titleMedium,
    )
}

@Composable
private fun SearchMessage(message: String) {
    Text(
        message,
        color = qhReadableContentColor(MutedStrong, Canvas),
        modifier = Modifier.padding(QhSpacing.md),
        style = MaterialTheme.typography.bodyMedium,
    )
}

@Composable
private fun SearchResultRow(title: String, subtitle: String, tag: String, border: BorderStroke, onClick: () -> Unit) {
    val chevron = if (LocalLayoutDirection.current == LayoutDirection.Ltr) QhIcons.Filled.ChevronRight
    else QhIcons.Filled.ChevronLeft
    MaterialSurface(color = Surface, shape = RoundedCornerShape(QhRadius.button), border = border) {
        QhTextButton(
            onClick = onClick,
            modifier = Modifier.fillMaxWidth().testTag(tag),
            contentPadding = PaddingValues(horizontal = QhSpacing.md, vertical = QhSpacing.sm),
        ) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(QhSpacing.xxs)) {
                Text(title, color = Ink, style = MaterialTheme.typography.titleSmall)
                if (subtitle.isNotBlank()) {
                    Text(subtitle, color = qhReadableContentColor(MutedStrong, Surface), style = MaterialTheme.typography.bodySmall)
                }
            }
            QhIcon(
                chevron,
                contentDescription = null,
                modifier = Modifier.padding(start = QhSpacing.xs),
                tint = MutedStrong,
                size = QhIconSize.sm,
            )
        }
    }
}
