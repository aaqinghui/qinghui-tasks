// Task list page composition for today, inbox, upcoming 7 days and lists. Completion is
// optimistic: a toggled row stays in its source section through a local snapshot until the
// repository reflects the change or the shared timeout elapses.
// Section order/grouping comes from the appearance scene (today/inbox/upcoming/work); completed
// visibility follows CompletedTasksMode, and manual reorder is disabled while selecting or while
// a completion is pending.
// Harmony counterpart: harmony/entry/src/main/ets/components/TaskListView.ets.
package com.qinghui.tasks

import com.qinghui.tasks.appearance.qhOrder
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhStyle
import android.os.SystemClock
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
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
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import com.qinghui.tasks.design.QhIcons as Icons
import com.qinghui.tasks.design.QhEmptyState
import com.qinghui.tasks.design.QhMenu
import com.qinghui.tasks.design.QhMenuOption
import com.qinghui.tasks.design.QhMenuSection
import com.qinghui.tasks.design.QhPageHeader
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.QhSpinner
import com.qinghui.tasks.design.QhTaskRow
import com.qinghui.tasks.design.QhTextButton
import com.qinghui.tasks.design.QhHorizontalDivider as HorizontalDivider
import com.qinghui.tasks.design.QhIcon as Icon
import com.qinghui.tasks.design.QhIconButton as IconButton
import androidx.compose.material3.MaterialTheme
import com.qinghui.tasks.design.QhOutlinedTextField as OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.commands.selectionId
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.TaskReorder
import com.qinghui.tasks.design.qhTopTitleAlign
import com.qinghui.tasks.design.qhTopTitleColor
import com.qinghui.tasks.design.QhRowDivider
import com.qinghui.tasks.data.isExternalCalendarTask
import com.qinghui.tasks.interaction.QhInteractionRules
import java.time.LocalDate
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

@Composable
internal fun TaskPageHeader(
    currentTab: TaskTab,
    title: String,
    pendingCount: Int,
    filterSummary: String,
    filterActive: Boolean,
    query: String,
    searchOpen: Boolean,
    sortMode: TaskSortMode?,
    onOpenDrawer: () -> Unit,
    onOpenFilter: () -> Unit,
    onToggleSearch: () -> Unit,
    onQueryChange: (String) -> Unit,
    onShowSort: () -> Unit,
    onStartSelection: (() -> Unit)? = null,
    allLists: Boolean = false,
    onSearchScope: ((Boolean) -> Unit)? = null,
    onTemplates: (() -> Unit)? = null,
    onSaveTemplate: (() -> Unit)? = null,
    namedFilter: Boolean = false,
    onBackToManagement: (() -> Unit)? = null,
    onPlanToday: (() -> Unit)? = null,
    onWeeklyReview: (() -> Unit)? = null,
) {
    QhPageHeader {
        Row(
            modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp).padding(horizontal = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            IconButton(onClick = onBackToManagement ?: onOpenDrawer) {
                if (onBackToManagement != null) Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "返回筛选器管理", tint = Ink)
                else Icon(Icons.Filled.Menu, contentDescription = "打开清单导航", tint = Ink)
            }
            Column(Modifier.weight(1f)) {
                Text(
                    title,
                    modifier = Modifier.fillMaxWidth(),
                    color = qhTopTitleColor(),
                    textAlign = qhTopTitleAlign(),
                    style = MaterialTheme.typography.headlineSmall,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            IconButton(onClick = onToggleSearch) {
                Icon(
                    if (searchOpen) Icons.Filled.Close else Icons.Filled.Search,
                    contentDescription = if (searchOpen) "关闭搜索" else "搜索任务",
                    tint = Ink,
                )
            }
            TaskOverflowMenu(
                sortMode, onShowSort, onStartSelection,
                onFilter = onOpenFilter.takeIf { currentTab == TaskTab.Lists },
                onWeeklyReview = onWeeklyReview.takeIf { currentTab == TaskTab.Today && !searchOpen },
                filterSummary = filterSummary, onTemplates = onTemplates, onSaveTemplate = onSaveTemplate, namedFilter = namedFilter,
            )
        }
        if (currentTab == TaskTab.Today && !searchOpen && query.isBlank()) {
            TodayPlanningSummary(todayDisplay(Task.today()), pendingCount, onPlanToday)
        }
        if (!searchOpen && currentTab == TaskTab.Inbox) {
            TaskFilterRail(
                summary = filterSummary,
                filterActive = filterActive,
                onOpenFilter = onOpenFilter,
            )
        }
        if (searchOpen) {
            SearchInputAndScope(query, allLists, onQueryChange, onSearchScope)
        }
    }
}

@Composable
private fun TaskOverflowMenu(
    sortMode: TaskSortMode?,
    onShowSort: () -> Unit,
    onStartSelection: (() -> Unit)?,
    onFilter: (() -> Unit)?,
    filterSummary: String,
    onTemplates: (() -> Unit)?,
    onSaveTemplate: (() -> Unit)?,
    namedFilter: Boolean,
    onWeeklyReview: (() -> Unit)?,
) {
    QhMenu(
        buttonDescription = "更多操作",
        sections = buildList {
            if (onWeeklyReview != null) {
                add(QhMenuSection(listOf(QhMenuOption("每周回顾", Icons.Filled.CalendarMonth,
                    opensPanel = true, onClick = onWeeklyReview))))
            }
            if (onFilter != null) {
                add(QhMenuSection(buildList {
                    add(QhMenuOption(if (namedFilter) "编辑筛选器" else "筛选", Icons.Filled.FilterAlt, value = filterSummary, opensPanel = true, onClick = onFilter))
                    if (onTemplates != null) add(QhMenuOption("清单模板", Icons.Filled.FolderOpen, opensPanel = true, onClick = onTemplates))
                    if (onSaveTemplate != null) add(QhMenuOption("保存为模板", Icons.Filled.Add, opensPanel = true, onClick = onSaveTemplate))
                }))
            }
            add(
                QhMenuSection(
                    listOf(
                        QhMenuOption(
                            label = "多选任务",
                            icon = Icons.Filled.Checklist,
                            enabled = onStartSelection != null,
                            opensPanel = true,
                        ) { onStartSelection?.invoke() },
                    ),
                ),
            )
            if (sortMode != null) {
                add(
                    QhMenuSection(
                        listOf(
                            QhMenuOption(
                                label = "排序方式",
                                icon = Icons.Filled.Sort,
                                value = if (sortMode == TaskSortMode.Manual) "手动" else sortMode.title,
                                opensPanel = true,
                                onClick = onShowSort,
                            ),
                        ),
                    ),
                )
            }
        },
    )
}

@Composable
internal fun HeaderSearchField(
    query: String,
    onQueryChange: (String) -> Unit,
    autoFocus: Boolean = true,
    modifier: Modifier = Modifier,
    compact: Boolean = false,
    hint: String = "搜索任务",
) {
    val focusRequester = remember { FocusRequester() }
    val focusManager = LocalFocusManager.current
    val keyboardController = LocalSoftwareKeyboardController.current
    LaunchedEffect(Unit) { if (autoFocus) focusRequester.requestFocus() }
    DisposableEffect(Unit) {
        onDispose { focusManager.clearFocus(force = true) }
    }
    OutlinedTextField(
        value = query,
        onValueChange = onQueryChange,
        modifier = modifier.fillMaxWidth().padding(horizontal = if (compact) 0.dp else 16.dp, vertical = 8.dp)
            .focusRequester(focusRequester).testTag("header-search-input"),
        placeholder = { Text(hint) },
        leadingIcon = if (compact) null else ({ Icon(Icons.Filled.Search, contentDescription = null, tint = Muted) }),
        trailingIcon = if (query.isNotBlank()) {
            {
                IconButton(onClick = { onQueryChange("") }) {
                    Icon(Icons.Filled.Close, contentDescription = "清空搜索", tint = Muted)
                }
            }
        } else {
            null
        },
        singleLine = true,
        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
        keyboardActions = KeyboardActions(
            onSearch = {
                focusManager.clearFocus(force = true)
                keyboardController?.hide()
            },
        ),
    )
}

@Composable
internal fun TaskListReadFeedback(
    hasSnapshot: Boolean,
    failed: Boolean,
    refreshing: Boolean,
    onRetry: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val retryLabel = if (refreshing) "正在重试…" else "重试"
    if (hasSnapshot) {
        Row(
            modifier.fillMaxWidth().padding(horizontal = QhSpacing.md),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(QhSpacing.sm),
        ) {
            Text(
                "刷新失败，下方仍显示上次读取的任务。",
                Modifier.weight(1f),
                color = MutedStrong,
                style = MaterialTheme.typography.bodySmall,
            )
            QhTextButton(enabled = !refreshing, onClick = onRetry) { Text(retryLabel) }
        }
    } else {
        Column(
            modifier.fillMaxWidth().padding(QhSpacing.lg),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(QhSpacing.sm, Alignment.CenterVertically),
        ) {
            if (!failed) QhSpinner()
            Text(
                if (failed) "无法读取任务列表" else "正在读取任务…",
                color = Ink,
                style = MaterialTheme.typography.titleMedium,
            )
            if (failed) QhTextButton(enabled = !refreshing, onClick = onRetry) { Text(retryLabel) }
        }
    }
}

@Composable
internal fun TaskPageContent(
    currentTab: TaskTab,
    currentTasks: List<Task>,
    overdueTasks: List<Task>,
    selectedDate: String,
    categories: List<TaskCategory>,
    projects: List<TaskProject>,
    kanbanStatuses: List<TaskKanbanStatus>,
    query: String,
    completedMode: CompletedTasksMode,
    sectionTitleOverride: String? = null,
    filterActive: Boolean = false,
    onTaskToggle: (Task) -> Unit,
    onTaskEdit: (Task) -> Unit,
    onTaskQuickActions: (Task) -> Unit,
    onSkipOccurrence: (Task) -> Unit,
    onMoveOverdue: (List<Task>, String) -> Unit,
    completionHoldMillis: Long = QhInteractionRules.completionHoldMillis.toLong(),
    onCompletionTransitionCountChanged: (Int) -> Unit = {},
    modifier: Modifier = Modifier,
    organization: TaskOrganizationState? = null,
    onManualReorder: ((TaskReorder) -> Unit)? = null,
) {
    val actualToday = Task.today()
    val visibleTasks = remember(currentTasks) { currentTasks.filterNot { it.isAbandoned } }
    val (baseActive, baseCompleted) = remember(visibleTasks) {
        visibleTasks.filterNot { it.completed } to visibleTasks.filter { it.completed }
    }
    val baseOverdue = if (currentTab == TaskTab.Today && query.isBlank()) overdueTasks else emptyList()
    val completionScope = rememberCoroutineScope()
    // Optimistic completion snapshots keep the toggled row in its source section until the
    // repository reflects the change, so it does not jump sections mid-animation. The shared
    // timeout releases a snapshot even if the data layer never catches up.
    val pendingCompletions = remember { mutableStateMapOf<String, TaskCompletionSnapshot>() }
    val latestCurrentTasks by rememberUpdatedState(currentTasks)
    val latestOverdueTasks by rememberUpdatedState(overdueTasks)
    val pending = pendingCompletions.values.toList()
    val active = remember(baseActive, pending) {
        mergeCompletionSnapshots(baseActive, pending, TaskCompletionSection.Active)
    }
    val completed = remember(baseCompleted, pending) {
        withoutCompletionSnapshots(baseCompleted, pending)
    }
    val overdue = remember(baseOverdue, pending) {
        mergeCompletionSnapshots(baseOverdue, pending, TaskCompletionSection.Overdue)
    }
    val pendingCount = remember(pending, currentTasks, overdueTasks) {
        pending.count { snapshot ->
            currentTasks.none { it.id == snapshot.task.id && !it.completed } &&
                overdueTasks.none { it.id == snapshot.task.id && !it.completed }
        }
    }
    LaunchedEffect(pendingCount) { onCompletionTransitionCountChanged(pendingCount) }
    DisposableEffect(Unit) { onDispose { onCompletionTransitionCountChanged(0) } }
    val hasVisibleActiveTask = active.isNotEmpty()
    if ((visibleTasks.isEmpty() && overdue.isEmpty() && pending.isEmpty()) ||
        (completedMode == CompletedTasksMode.Hide && !hasVisibleActiveTask && overdue.isEmpty())
    ) {
        LazyColumn(modifier.fillMaxSize()) {
            item {
                Box(Modifier.fillParentMaxSize()) {
                    // Empty-state precedence: search miss, all done, filtered empty, then tab empty.
                    EmptyState(
                        title = if (query.isNotBlank()) {
                            "没有找到匹配任务"
                        } else if (visibleTasks.isNotEmpty()) {
                            "待办都完成了"
                        } else if (filterActive) {
                            "这里暂时没有待办"
                        } else {
                            when (currentTab) {
                                TaskTab.Today -> "今天没有安排"
                                TaskTab.Upcoming -> "未来没有待办"
                                TaskTab.Inbox -> "收集箱是空的"
                                TaskTab.Lists -> "这份清单还没有任务"
                                else -> "这里还没有任务"
                            }
                        },
                        subtitle = when {
                            query.isNotBlank() -> "换个关键词再试试"
                            visibleTasks.isNotEmpty() -> "可在已完成任务中查看"
                            filterActive -> "点「＋」记一件事，或换个筛选条件看看。"
                            else -> ""
                        },
                        icon = when (currentTab) {
                            TaskTab.Inbox -> Icons.Filled.Inbox
                            TaskTab.Today -> Icons.Filled.Today
                            TaskTab.Upcoming -> Icons.AutoMirrored.Filled.EventNote
                            else -> Icons.Filled.Tune
                        },
                        modifier = Modifier.fillMaxSize(),
                    )
                }
            }
        }
        return
    }

    val sectionTitle = if (query.isNotBlank()) {
        "搜索结果"
    } else if (!sectionTitleOverride.isNullOrBlank()) {
        sectionTitleOverride
    } else {
        when (currentTab) {
            TaskTab.Today -> "今天"
            TaskTab.Inbox -> "收集箱"
            TaskTab.Upcoming -> "未来 7 天"
            TaskTab.Lists -> "任务"
            else -> "任务"
        }
    }
    val rowActions = TaskPageRowActions(onTaskToggle, onTaskEdit, onTaskQuickActions, onSkipOccurrence)
    // Ignore taps while selecting or while this row is already pending; the snapshot is keyed by
    // task id so repeated taps cannot stack animations.
    fun requestCompletion(task: Task, section: TaskCompletionSection, source: List<Task>) {
        if (!shouldStartCompletionTransition(
                selecting = organization?.selecting == true,
                task = task,
                pending = pendingCompletions.values,
            )
        ) return
        val startedAt = SystemClock.elapsedRealtime()
        pendingCompletions[task.id] = completionSnapshot(task, source, section)
        completionScope.launch {
            delay(completionHoldMillis)
            while (!shouldReleaseCompletionSnapshot(
                    taskId = task.id,
                    currentTasks = latestCurrentTasks,
                    overdueTasks = latestOverdueTasks,
                    elapsedMillis = SystemClock.elapsedRealtime() - startedAt,
                    holdMillis = completionHoldMillis,
                    timeoutMillis = QhInteractionRules.completionTimeoutMillis.toLong(),
                )
            ) {
                delay(50)
            }
            pendingCompletions.remove(task.id)
        }
        onTaskToggle(task)
    }
    val activeRowActions = rowActions.copy(
        onToggle = { task -> requestCompletion(task, TaskCompletionSection.Active, active) },
    )
    val overdueRowActions = rowActions.copy(
        onToggle = { task -> requestCompletion(task, TaskCompletionSection.Overdue, overdue) },
    )
    val listState = rememberLazyListState()
    val manualDrag = if (onManualReorder != null && organization?.selecting != true && pending.isEmpty()) {
        rememberTaskManualDrag(active, listState, onManualReorder)
    } else null
    val direction = LocalLayoutDirection.current
    // Collapse state is per tab/date and resets when the completed display mode changes.
    var completedExpanded by rememberSaveable(currentTab, selectedDate) {
        mutableStateOf(completedMode == CompletedTasksMode.Show)
    }
    LaunchedEffect(completedMode) {
        completedExpanded = completedMode == CompletedTasksMode.Show
    }
    var previousQuery by rememberSaveable { mutableStateOf(query) }
    // A new query restarts the list at the top; clearing it keeps the current position.
    LaunchedEffect(query) {
        if (query != previousQuery) {
            if (query.isNotBlank()) listState.scrollToItem(0)
            previousQuery = query
        }
    }
    val scene = when (currentTab) {
        TaskTab.Today -> "today"
        TaskTab.Inbox -> "inbox"
        TaskTab.Upcoming -> "upcoming"
        else -> "work"
    }
    // Slot order is configurable per scene; the completed slot is appended last.
    val order = qhOrder(scene, when (scene) {
        "upcoming" -> listOf("tomorrow", "weekend")
        "inbox" -> listOf("open", "done")
        else -> listOf("group1", "group2")
    })
    val todayDate = remember(actualToday) { LocalDate.parse(actualToday) }
    val activeSlots = remember(active, scene, todayDate, query, order, onManualReorder != null) {
        when {
            query.isNotBlank() || onManualReorder != null ->
                mapOf(order.first { it != "done" && (scene != "today" || it != "group2") } to active)
            scene == "work" -> {
                val (todayRows, later) = active.partition { it.scheduleDate == actualToday }
                mapOf("group1" to todayRows, "group2" to later)
            }
            scene == "upcoming" -> {
                val tomorrow = todayDate.plusDays(1).toString()
                active.groupBy { task ->
                    val date = runCatching { LocalDate.parse(task.scheduleDate) }.getOrNull()
                    when {
                        task.scheduleDate == tomorrow -> "tomorrow"
                        date?.dayOfWeek?.value?.let { it in 6..7 } == true -> "weekend"
                        else -> "other"
                    }
                }
            }
            scene == "inbox" -> mapOf("open" to active)
            else -> mapOf("group1" to active)
        }
    }
    val completedSlot = when (scene) { "today" -> "group2"; "inbox" -> "done"; else -> "completed" }
    val allSlots = order + (if (scene == "upcoming") listOf("other") else emptyList()) +
        (if (completedSlot == "completed") listOf(completedSlot) else emptyList())
    Box(modifier.fillMaxWidth().clipToBounds()) {
        LazyColumn(
            state = listState,
            modifier = Modifier.fillMaxWidth().testTag("task-page-list").then(
                if (manualDrag == null) Modifier else Modifier.captureTaskDrag(manualDrag, direction),
            ),
            contentPadding = androidx.compose.foundation.layout.PaddingValues(
                start = taskListHorizontalPadding,
                end = taskListHorizontalPadding,
                top = 8.dp,
                bottom = 100.dp,
            ),
        ) {
            if (currentTab == TaskTab.Today && overdue.isNotEmpty()) {
                item {
                    Spacer(Modifier.height(6.dp))
                    TaskSectionHeader(
                        title = "已过期",
                        count = overdue.size,
                        accentColor = HighRed,
                        actionLabel = if (organization?.selecting == true) null else "顺延",
                        onAction = if (organization?.selecting == true) null else ({ onMoveOverdue(overdue, actualToday) }),
                    )
                }
                itemsIndexed(overdue, key = { _, task -> "overdue-${task.id}" }) { index, task ->
                    TaskSectionRow(
                        isLast = index == overdue.lastIndex,
                        modifier = Modifier.animateItem(
                            fadeOutSpec = tween(
                                QhInteractionRules.emphasizedMillis,
                                easing = FastOutSlowInEasing,
                            ),
                        ),
                    ) {
                        TaskPageRow(
                            task = task,
                            categories = categories,
                            projects = projects,
                            kanbanStatuses = kanbanStatuses,
                            referenceDate = actualToday,
                            actions = overdueRowActions,
                            organization = organization,
                            showDivider = index != overdue.lastIndex,
                            completionPending = task.id in pendingCompletions,
                        )
                    }
                }
                item { Spacer(Modifier.height(12.dp)) }
            }
            for (slot in allSlots) {
                if (slot == completedSlot) {
                    if (completed.isNotEmpty() && completedMode != CompletedTasksMode.Hide) {
                        item("completed-space") { Spacer(Modifier.height(12.dp)) }
                        val completedCollapsible = completedMode == CompletedTasksMode.Collapse
                        val showCompleted = completedExpanded || completedMode == CompletedTasksMode.Show
                        item {
                            TaskSectionHeader(
                                title = "已完成",
                                count = completed.size,
                                accentColor = Green,
                                expanded = if (completedCollapsible) completedExpanded else null,
                                onToggle = if (completedCollapsible) ({ completedExpanded = !completedExpanded }) else null,
                                hasRowsBelow = showCompleted,
                            )
                        }
                        if (showCompleted) {
                            itemsIndexed(completed, key = { _, task -> "completed-${task.id}" }) { index, task ->
                                TaskSectionRow(
                                    isLast = index == completed.lastIndex,
                                    modifier = Modifier.animateItem(
                                        fadeOutSpec = tween(
                                            QhInteractionRules.emphasizedMillis,
                                            easing = FastOutSlowInEasing,
                                        ),
                                    ),
                                ) {
                                    TaskPageRow(
                                        task = task,
                                        categories = categories,
                                        projects = projects,
                                        kanbanStatuses = kanbanStatuses,
                                        referenceDate = actualToday,
                                        actions = rowActions,
                                        organization = organization,
                                        manualDrag = manualDrag,
                                        showDivider = index != completed.lastIndex,
                                    )
                                }
                            }
                        }
                    }
                } else {
                    val groupRows = activeSlots[slot].orEmpty()
                    if (groupRows.isEmpty() && !(scene == "today" && slot == "group1")) continue
                    val groupTitle = when {
                        query.isNotBlank() || onManualReorder != null -> sectionTitle
                        scene == "work" && slot == "group1" -> "今天"
                        scene == "work" && slot == "group2" -> "稍后"
                        scene == "upcoming" && slot == "tomorrow" -> calendarAgendaDateLabel(todayDate.plusDays(1).toString())
                        scene == "upcoming" && slot == "weekend" -> "周末"
                        else -> sectionTitle
                    }
                    item("active-header-$slot") {
                        TaskSectionHeader(
                            title = groupTitle,
                            count = groupRows.size,
                            accentColor = Blue,
                            hasRowsBelow = groupRows.isNotEmpty(),
                        )
                    }
                    if (groupRows.isEmpty()) {
                        item {
                            TaskSectionEmptyRow(
                                text = if (currentTab == TaskTab.Today) "这一天没有安排" else "当前没有待办任务",
                            )
                        }
                    }
                    itemsIndexed(groupRows, key = { _, task -> "active-${task.id}" }) { index, task ->
                        TaskSectionRow(
                            isLast = index == groupRows.lastIndex,
                            modifier = Modifier.animateItem(
                                fadeOutSpec = tween(
                                    QhInteractionRules.emphasizedMillis,
                                    easing = FastOutSlowInEasing,
                                ),
                            ),
                        ) {
                            TaskPageRow(
                                task = task,
                                categories = categories,
                                projects = projects,
                                kanbanStatuses = kanbanStatuses,
                                referenceDate = actualToday,
                                actions = activeRowActions,
                                organization = organization,
                                manualDrag = manualDrag,
                                showDivider = index != groupRows.lastIndex,
                                completionPending = task.id in pendingCompletions,
                                groupDate = actualToday.takeIf {
                                    currentTab == TaskTab.Today && selectedDate == actualToday && query.isBlank()
                                },
                            )
                        }
                    }
                }
            }
        }
        TaskManualDragPreview(manualDrag)
    }
}

private data class TaskPageRowActions(
    val onToggle: (Task) -> Unit,
    val onEdit: (Task) -> Unit,
    val onQuickActions: (Task) -> Unit,
    val onSkip: (Task) -> Unit,
)

@Composable
private fun TaskPageRow(
    task: Task,
    categories: List<TaskCategory>,
    projects: List<TaskProject>,
    kanbanStatuses: List<TaskKanbanStatus>,
    referenceDate: String,
    actions: TaskPageRowActions,
    organization: TaskOrganizationState?,
    showDivider: Boolean,
    groupDate: String? = null,
    manualDrag: TaskManualDragState? = null,
    completionPending: Boolean = false,
) {
    val selecting = organization?.selecting == true && !isExternalCalendarTask(task)
    val activate: () -> Unit = {
        when {
            completionPending -> Unit
            selecting -> organization?.toggle(task)
            else -> actions.onEdit(task)
        }
    }
    val row: @Composable (Modifier, Boolean) -> Unit = { rowModifier, divider ->
        QhTaskRow(
            task = task,
            categories = categories,
            projects = projects,
            kanbanStatuses = kanbanStatuses,
            referenceDate = referenceDate,
            groupDate = groupDate,
            onToggle = {
                when {
                    completionPending -> Unit
                    selecting -> organization?.toggle(task)
                    else -> actions.onToggle(task)
                }
            },
            onEdit = activate,
            onSkipInstance = if (!selecting && !task.completed && task.repeatInstanceDate != null) {
                { actions.onSkip(task) }
            } else null,
            onQuickActions = if (selecting || completionPending) null else ({ actions.onQuickActions(task) }),
            modifier = rowModifier,
            showDivider = divider,
            selectionChecked = if (selecting) task.selectionId() in organization?.selected.orEmpty() else null,
            completionTransition = completionPending,
            completionPending = completionPending,
        )
    }
    if (manualDrag == null) {
        row(Modifier, showDivider)
    } else {
        Column(TaskManualDropMarker(Modifier.fillMaxWidth(), task, manualDrag)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                row(Modifier.weight(1f), false)
                TaskManualDragHandle(task, manualDrag)
            }
            if (showDivider) QhRowDivider()
        }
    }
}

@Composable
internal fun SectionHeading(title: String, count: Int, color: Color) {
    Row(
        Modifier.fillMaxWidth().padding(start = 7.dp, top = 20.dp, bottom = 7.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(7.dp).clip(CircleShape).background(color))
        Spacer(Modifier.width(8.dp))
        Text(title, color = Ink, style = MaterialTheme.typography.titleSmall)
        Spacer(Modifier.width(6.dp))
        Text(count.toString(), color = Muted, style = MaterialTheme.typography.labelMedium)
    }
}

@Composable
internal fun EmptyState(
    title: String,
    subtitle: String,
    icon: ImageVector,
    modifier: Modifier = Modifier,
) {
    QhEmptyState(
        title = title,
        body = subtitle,
        icon = icon,
        modifier = modifier.padding(bottom = 96.dp),
    )
}
