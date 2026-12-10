// Global search over tasks, lists and tags. Queries are debounced and filtered off the main
// thread; matched fields, tag "#" handling and external-event exclusion come from
// QhControlPolicy. The scope toggle decides whether list/tag results are included.
// Search state survives tab switches but is recreated per data generation; a keyword change
// resets the result scroll.
// Harmony counterpart: pages/TaskSearchPage.ets.
package com.qinghui.tasks

import androidx.compose.ui.Alignment
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.appearance.QhAppearanceScene
import com.qinghui.tasks.appearance.QhLayout
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhLayout
import com.qinghui.tasks.appearance.qhOrder
import com.qinghui.tasks.appearance.qhStyle
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.selection.selectableGroup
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
import com.qinghui.tasks.design.QhChip
import com.qinghui.tasks.design.QhChipVariant
import com.qinghui.tasks.design.QhIcon
import com.qinghui.tasks.design.QhIconSize
import com.qinghui.tasks.design.QhIcons
import com.qinghui.tasks.design.QhRadius
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.QhTextButton
import com.qinghui.tasks.design.qhReadableContentColor
import com.qinghui.tasks.interaction.QhControlPolicy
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

// State is recreated per data generation; a keyword change resets the result scroll.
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
    fun field(name: String) = name in QhControlPolicy.searchGlobalFields
    // A leading "#" narrows matching to tag names and is stripped before comparison.
    val tagKeyword = if (QhControlPolicy.searchTagHashPrefix && keyword.startsWith("#")) {
        keyword.drop(1)
    } else {
        keyword
    }
    fun String.matchesTag() = tagKeyword.isNotEmpty() && contains(tagKeyword, ignoreCase = true)
    return GlobalTaskSearchResults(
        tasks = tasks.filter { task ->
            !task.deleted &&
                !(QhControlPolicy.searchExcludeExternalCalendar && isExternalCalendarTask(task)) &&
                ((field("title") && task.title.matches()) ||
                    (field("note") && task.note.matches()) ||
                    (field("url") && task.url.matches()) ||
                    (field("checklist") && task.checklistItems.any { it.title.matches() }) ||
                    (field("tag") && task.tagIds.any { tagNames[task.projectId]?.get(it)?.matchesTag() == true }) ||
                    (field("status") && statusNames[task.projectId]?.get(task.kanbanStatus)?.matches() == true))
        }.sortedWith(compareBy<Task> { it.completed }.thenByDescending { it.updatedAt }),
        projects = projectsById.values.filter { projectDisplayName(it).matches() },
        tags = projects.flatMap { project ->
            project.tags.filter { it.name.matchesTag() }.map { project to it }
        },
    )
}

@Composable
internal fun SearchScopeControl(
    allLists: Boolean,
    adjacent: Color = Surface,
    modifier: Modifier = Modifier,
    onChange: (Boolean) -> Unit,
) {
    val style = qhStyle(QhRole.Segment)
    Row(
        modifier.fillMaxWidth()
            .background(style.accent?.soft ?: ControlSurface, style.shape(QhRadius.md))
            .padding(style.space(QhSpacing.xxs))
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
internal fun SearchInputAndScope(
    query: String,
    allLists: Boolean,
    onQuery: (String) -> Unit,
    onScope: ((Boolean) -> Unit)?,
) = QhAppearanceScene("search") {
    if (onScope == null) {
        HeaderSearchField(query, onQuery, hint = if (allLists) "任务、清单或标签" else "搜索当前范围", autoFocus = query.isBlank())
        return@QhAppearanceScene
    }
    val preferInline = qhLayout(QhLayout.Search) == "inline"
    val largeFont = LocalDensity.current.fontScale >= QhControlPolicy.largeFontScale
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        // Inline scope needs both the appearance layout and enough width; large fonts stack instead.
        if (preferInline && !largeFont && maxWidth >= QhControlPolicy.inlineSearchWidth.dp) {
            Row(
                Modifier.fillMaxWidth().padding(horizontal = QhSpacing.xs),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs),
            ) {
                HeaderSearchField(query, onQuery, hint = if (allLists) "任务、清单或标签" else "搜索当前范围", autoFocus = query.isBlank(), modifier = Modifier.weight(1f), compact = true)
                SearchScopeControl(allLists, Canvas, Modifier.width(154.dp), onScope)
            }
        } else {
            Column {
                HeaderSearchField(query, onQuery, hint = if (allLists) "任务、清单或标签" else "搜索当前范围", autoFocus = query.isBlank())
                SearchScopeControl(allLists, Canvas, Modifier.padding(horizontal = QhSpacing.md, vertical = QhSpacing.xs), onScope)
            }
        }
    }
}

@Composable
internal fun WorkspaceSearchResults(
    state: GlobalTaskSearchState,
    query: String,
    tasks: List<Task>,
    projects: List<TaskProject>,
    statuses: List<TaskKanbanStatus>,
    includeOrganization: Boolean,
    onTask: (Task) -> Unit,
    onProject: (TaskProject, ProjectTag?) -> Unit,
) = QhAppearanceScene("search") {
    val keyword = query.trim()
    var result by remember(keyword, tasks, projects, statuses, includeOrganization) {
        mutableStateOf<GlobalTaskSearchResults?>(null)
    }
    // Debounce typing and filter off the main thread; result is keyed to the keyword so stale
    // work is discarded.
    LaunchedEffect(keyword, tasks, projects, statuses, includeOrganization) {
        if (keyword.isNotEmpty()) {
            delay(130)
            result = withContext(Dispatchers.Default) {
                val hits = searchTasksAndOrganization(keyword, tasks, projects, statuses)
                if (includeOrganization) hits else GlobalTaskSearchResults(tasks = hits.tasks)
            }
        }
    }
    val projectsById = remember(projects) { projects.associateBy { it.id } }
    val order = qhOrder("search", listOf("group1", "group2"))
    Column(Modifier.fillMaxSize().background(Canvas).imePadding()) {
        val current = result
        // result == null while the debounce/filter is in flight; a blank query renders nothing.
        when {
            query.isBlank() -> Unit
            current == null -> SearchMessage("正在查找…")
            current.tasks.isEmpty() && current.projects.isEmpty() && current.tags.isEmpty() ->
                SearchMessage("没有找到结果")
            else -> LazyColumn(
                state = state.listState,
                contentPadding = PaddingValues(horizontal = QhSpacing.md, vertical = QhSpacing.xs),
                verticalArrangement = Arrangement.spacedBy(QhSpacing.xs),
                modifier = Modifier.weight(1f).fillMaxWidth().testTag("global-search-results"),
            ) {
                for (slot in order) {
                    if (slot == "group1") {
                        if (current.tasks.isNotEmpty()) {
                            item("tasks") { SearchHeading("任务") }
                            items(current.tasks, key = { "task:${it.id}" }, contentType = { "result" }) { task ->
                                SearchResultRow(
                                    title = task.title,
                                    subtitle = projectsById[task.projectId]?.let(::projectDisplayName) ?: "未知清单",
                                    tag = "search-task-${task.id}",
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
                                ) { onProject(project, null) }
                            }
                        }
                    } else {
                        if (current.tags.isNotEmpty()) {
                            item("tags") { SearchHeading("标签") }
                            items(current.tags, key = { (project, tag) -> "tag:${project.id}:${tag.id}" }, contentType = { "result" }) { (project, tag) ->
                                SearchResultRow(
                                    title = "#${tag.name}",
                                    subtitle = projectDisplayName(project),
                                    tag = "search-tag-${project.id}-${tag.id}",
                                ) { onProject(project, tag) }
                            }
                        }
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
        modifier = Modifier.padding(top = qhStyle(QhRole.Heading).space(QhSpacing.xs)).semantics { heading() },
        color = qhStyle(QhRole.Heading).accent?.emphasis ?: Ink,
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
private fun SearchResultRow(title: String, subtitle: String, tag: String, onClick: () -> Unit) {
    val card = qhStyle(QhRole.Card)
    val row = qhStyle(QhRole.Row)
    val chevron = if (LocalLayoutDirection.current == LayoutDirection.Ltr) QhIcons.Filled.ChevronRight
    else QhIcons.Filled.ChevronLeft
    MaterialSurface(color = card.accent?.soft ?: Surface, shape = card.shape(QhRadius.button)) {
        QhTextButton(
            onClick = onClick,
            modifier = Modifier.fillMaxWidth().testTag(tag),
            contentPadding = PaddingValues(horizontal = QhSpacing.md, vertical = row.space(QhSpacing.sm)),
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
                tint = row.accent?.emphasis ?: MutedStrong,
                size = QhIconSize.sm,
            )
        }
    }
}
