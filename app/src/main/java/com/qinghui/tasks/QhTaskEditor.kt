package com.qinghui.tasks

import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.appearance.QhAppearanceScene
import com.qinghui.tasks.appearance.QhLayout
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhLayout
import com.qinghui.tasks.appearance.qhOrder
import com.qinghui.tasks.appearance.qhStyle
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import com.qinghui.tasks.design.QhIcons as Icons
import com.qinghui.tasks.design.QhAlertDialog as AlertDialog
import com.qinghui.tasks.design.QhCheckbox as Checkbox
import com.qinghui.tasks.design.QhButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import com.qinghui.tasks.design.QhTextButton as TextButton
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.InputMode
import androidx.compose.ui.platform.LocalInputModeManager
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.data.ProjectTag
import com.qinghui.tasks.commands.taskKanbanForProject
import com.qinghui.tasks.commands.taskTagsForProject
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskChecklistItem
import com.qinghui.tasks.data.TaskChecklistItems
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.TaskPriority
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.TaskTagIds
import org.json.JSONObject
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale

internal data class QhTaskEditorResult(
    val title: String,
    val note: String,
    val date: String,
    val time: String,
    val reminderTimesJson: String,
    val repeatJson: String,
    val priority: TaskPriority,
    val categoryId: String,
    val projectId: String,
    val parentId: String,
    val endDate: String,
    val endTime: String,
    val url: String,
    val kanbanStatus: String,
    val checklistItemsJson: String,
    val tagIdsJson: String,
    val completed: Boolean,
    val deadlineDate: String = "",
)

private val checklistDraftSaver = listSaver<List<TaskChecklistItem>, Any>(
    save = { items -> items.flatMap { listOf(it.id, it.title, it.completed) } },
    restore = { values -> values.chunked(3).map { TaskChecklistItem(it[0] as String, it[1] as String, it[2] as Boolean) } },
)

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun QhTaskEditor(
    initialTask: Task?,
    saving: Boolean,
    initialTitle: String,
    initialNote: String,
    categories: List<TaskCategory>,
    kanbanStatuses: List<TaskKanbanStatus>,
    projects: List<TaskProject>,
    taskOptions: List<Task>,
    defaultProjectId: String,
    defaultCategoryId: String,
    defaultTagIdsJson: String,
    defaultPriority: TaskPriority,
    defaultDueDate: String,
    defaultDueTime: String,
    defaultEndDate: String = "",
    defaultEndTime: String = "",
    defaultRepeatJson: String = "",
    defaultChecklistItemsJson: String = "",
    defaultReminderTimesJson: String,
    onDismiss: () -> Unit,
    onProjectTagsChanged: (String, List<ProjectTag>) -> Unit,
    onSave: (QhTaskEditorResult) -> Unit,
    onDelete: (Task) -> Unit,
) = QhAppearanceScene("editor") {
    var title by rememberSaveable(initialTask?.id) { mutableStateOf(initialTask?.title ?: initialTitle) }
    var note by rememberSaveable(initialTask?.id) { mutableStateOf(initialTask?.note ?: initialNote) }
    val originalChecklist = remember(initialTask?.checklistItemsJson, defaultChecklistItemsJson) {
        TaskChecklistItems.decode(initialTask?.checklistItemsJson ?: defaultChecklistItemsJson)
    }
    var checklistItems by rememberSaveable(initialTask?.id, stateSaver = checklistDraftSaver) {
        mutableStateOf(originalChecklist)
    }
    var tagIdsJson by rememberSaveable(initialTask?.id) {
        mutableStateOf(initialTask?.tagIdsJson ?: defaultTagIdsJson)
    }
    var date by rememberSaveable(initialTask?.id) { mutableStateOf(initialTask?.dueDate ?: defaultDueDate) }
    var deadlineDate by rememberSaveable(initialTask?.id) { mutableStateOf(initialTask?.deadlineDate.orEmpty()) }
    var time by rememberSaveable(initialTask?.id) { mutableStateOf(initialTask?.dueTime ?: defaultDueTime) }
    var endDate by rememberSaveable(initialTask?.id) {
        mutableStateOf(initialTask?.endDate ?: defaultEndDate)
    }
    var endTime by rememberSaveable(initialTask?.id) {
        mutableStateOf(initialTask?.endTime ?: defaultEndTime)
    }
    var url by rememberSaveable(initialTask?.id) { mutableStateOf(initialTask?.url.orEmpty()) }
    var reminderTimesJson by rememberSaveable(initialTask?.id) {
        mutableStateOf(initialTask?.reminderTimesJson ?: defaultReminderTimesJson)
    }
    var repeatJson by rememberSaveable(initialTask?.id) {
        mutableStateOf(initialTask?.repeatJson ?: defaultRepeatJson)
    }
    var parentId by rememberSaveable(initialTask?.id) { mutableStateOf(initialTask?.parentId.orEmpty()) }
    var priority by rememberSaveable(initialTask?.id) {
        mutableStateOf(initialTask?.priority ?: defaultPriority)
    }
    var category by rememberSaveable(initialTask?.id) {
        mutableStateOf(initialTask?.categoryId ?: defaultCategoryId)
    }
    var kanbanStatus by rememberSaveable(initialTask?.id) {
        mutableStateOf(initialTask?.kanbanStatus.orEmpty())
    }
    var projectId by rememberSaveable(initialTask?.id) {
        mutableStateOf(initialTask?.projectId ?: defaultProjectId)
    }
    var completed by rememberSaveable(initialTask?.id) {
        mutableStateOf(initialTask?.completed ?: false)
    }
    var showAdvanced by rememberSaveable(initialTask?.id) { mutableStateOf(false) }
    var showDeleteConfirmation by remember { mutableStateOf(false) }
    var showDiscardConfirmation by remember { mutableStateOf(false) }
    var showTagPicker by remember { mutableStateOf(false) }
    var categoryMenuExpanded by remember { mutableStateOf(false) }
    var parentMenuExpanded by remember { mutableStateOf(false) }
    var kanbanMenuExpanded by remember { mutableStateOf(false) }
    var showRepeatSettings by remember { mutableStateOf(false) }
    var showChecklistEditor by rememberSaveable(initialTask?.id) { mutableStateOf(false) }
    var showDeadlinePicker by remember { mutableStateOf(false) }
    var showStartDatePicker by remember { mutableStateOf(false) }
    var showStartTimePicker by remember { mutableStateOf(false) }
    var showEndDatePicker by remember { mutableStateOf(false) }
    var showEndTimePicker by remember { mutableStateOf(false) }
    var showReminderTimePicker by remember { mutableStateOf(false) }

    var mode by rememberSaveable(initialTask?.id) {
        mutableStateOf(if (initialTask == null) TaskDetailMode.Edit else TaskDetailMode.Peek)
    }
    var focusPart by rememberSaveable(initialTask?.id) {
        mutableStateOf(if (initialTask == null) TaskTextPart.Title else null)
    }
    var caret by rememberSaveable(initialTask?.id) { mutableStateOf(0) }
    var closing by remember { mutableStateOf(false) }
    fun edit(part: TaskTextPart, offset: Int) {
        caret = offset
        focusPart = part
        mode = TaskDetailMode.Edit
    }

    val tagIds = remember(tagIdsJson) { TaskTagIds.decode(tagIdsJson) }
    fun updateChecklist(items: List<TaskChecklistItem>) {
        checklistItems = items
    }
    fun updateTagIds(ids: List<String>) {
        tagIdsJson = TaskTagIds.encode(ids)
    }
    val categoryChoices = if (categories.any { it.id == category }) categories else {
        listOf(TaskCategory(category, category, "#27AE60")) + categories
    }
    val activeProjects = projects.filterNot { it.archived }
    val projectChoices = if (activeProjects.any { it.id == projectId }) activeProjects else {
        listOf(TaskProject(projectId, projectId, "#5479D4")) + activeProjects
    }
    val selectedProject = projectChoices.firstOrNull { it.id == projectId }
    val selectedProjectLabel = selectedProject?.let(::projectDisplayName) ?: "收集箱"
    val selectedCategoryLabel = categoryChoices.firstOrNull { it.id == category }?.name ?: "生活"
    val parentChoices = taskOptions.filter {
        !it.deleted && it.parentId.isNullOrBlank() && it.id != initialTask?.id && it.repeatSeriesId == null
    }.distinctBy { it.id }
    val parentLabel = parentChoices.firstOrNull { it.id == parentId }?.title
        ?: if (parentId.isBlank()) "无" else "上级任务不可用"
    val isSingleOccurrence = initialTask?.repeatSeriesId != null && initialTask.repeatInstanceDate != null
    val isRepeatSeries = initialTask?.isRepeating == true && initialTask.repeatInstanceDate == null
    val currentRepeatLabel = repeatRuleLabel(repeatJson)
    val repeatConfig = remember(repeatJson) {
        runCatching { JSONObject(repeatJson) }.getOrElse { JSONObject() }
    }
    val repeatEnabled = repeatConfig.optBoolean("enabled", false)
    val validRepeatConfig = !repeatEnabled || runCatching {
        val interval = repeatConfig.optInt("interval", 1)
        interval in 1..99 && when (repeatConfig.optString("endType", "never")) {
            "date" -> LocalDate.parse(repeatConfig.optString("endDate")) >=
                LocalDate.parse(date.ifBlank { Task.today() })
            "count" -> repeatConfig.optInt("endCount", 0) in 1..9999
            else -> true
        }
    }.getOrDefault(false)
    val validRepeatEnd = if (isSingleOccurrence) date.isNotBlank() else validRepeatConfig
    val validDateRange = date.isBlank() || endDate.isBlank() ||
        runCatching { LocalDate.parse(endDate) >= LocalDate.parse(date) }.getOrDefault(false)
    val dirty = title != (initialTask?.title ?: initialTitle) || note != (initialTask?.note ?: initialNote) ||
        checklistItems != originalChecklist || tagIdsJson != (initialTask?.tagIdsJson ?: defaultTagIdsJson) ||
        date != (initialTask?.dueDate ?: defaultDueDate) || deadlineDate != initialTask?.deadlineDate.orEmpty() ||
        time != (initialTask?.dueTime ?: defaultDueTime) || endDate != (initialTask?.endDate ?: defaultEndDate) ||
        endTime != (initialTask?.endTime ?: defaultEndTime) || url != initialTask?.url.orEmpty() ||
        reminderTimesJson != (initialTask?.reminderTimesJson ?: defaultReminderTimesJson) ||
        repeatJson != (initialTask?.repeatJson ?: defaultRepeatJson) || parentId != initialTask?.parentId.orEmpty() ||
        priority != (initialTask?.priority ?: defaultPriority) || category != (initialTask?.categoryId ?: defaultCategoryId) ||
        kanbanStatus != initialTask?.kanbanStatus.orEmpty() || projectId != (initialTask?.projectId ?: defaultProjectId) ||
        completed != (initialTask?.completed ?: false)
    fun requestDismiss() {
        if (saving) return
        if (dirty) showDiscardConfirmation = true else closing = true
    }

    fun save() {
        if (title.isBlank() || saving || !validRepeatEnd || !validDateRange) return
        onSave(
            QhTaskEditorResult(
                title = title,
                note = note,
                date = date,
                deadlineDate = deadlineDate,
                time = time,
                reminderTimesJson = reminderTimesJson,
                repeatJson = repeatJson,
                priority = priority,
                categoryId = category,
                projectId = projectId,
                parentId = parentId,
                endDate = endDate,
                endTime = endTime,
                url = url,
                kanbanStatus = kanbanStatus,
                checklistItemsJson = TaskChecklistItems.encode(
                    checklistItems.filter { it.title.isNotBlank() },
                ),
                tagIdsJson = tagIdsJson,
                completed = completed,
            ),
        )
    }

    val actionsAtTop = qhLayout(QhLayout.Actions) == "top"
    var menu by remember(initialTask?.id) { mutableStateOf<EditorMenu?>(null) }
    val anchorFocus = remember { EditorMenu.entries.associateWith { FocusRequester() } }
    val inputModeManager = LocalInputModeManager.current
    fun closeMenu() {
        val previous = menu ?: return
        menu = null
        if (inputModeManager.inputMode == InputMode.Keyboard) anchorFocus.getValue(previous).requestFocus()
    }
    var headerBounds by remember { mutableStateOf(Rect.Zero) }
    val order = qhOrder("editor", listOf("checklist", "schedule", "tags"))
    val sheetStyle = qhStyle(QhRole.Sheet)
    val inputStyle = qhStyle(QhRole.Input)
    val corner = sheetStyle.corner(28.dp)
    val saveAction: @Composable () -> Unit = {
        Row(
            Modifier.fillMaxWidth().padding(horizontal = 18.dp, vertical = 8.dp),
            horizontalArrangement = Arrangement.End,
        ) {
            QhButton(
                onClick = ::save,
                enabled = title.isNotBlank() && !saving && validRepeatEnd && validDateRange,
                modifier = (if (actionsAtTop) Modifier else Modifier.fillMaxWidth()).testTag("editor-save-task"),
            ) { Text(if (saving) "保存中…" else "保存任务") }
        }
    }
    val editing = mode == TaskDetailMode.Edit
    val showSave = editing || showAdvanced || dirty
    val saveAlreadyVisible = remember(editing) { dirty || showAdvanced }
    val cursorColor = inputStyle.accent?.emphasis ?: Blue
    QhTaskDetailSheet(
        canExpand = initialTask != null,
        editing = editing,
        expanded = initialTask != null && mode != TaskDetailMode.Peek,
        closing = closing, color = sheetStyle.accent?.soft ?: Surface, corner = corner,
        onExpand = { if (mode == TaskDetailMode.Peek) mode = TaskDetailMode.Read },
        onBack = {
            when {
                menu != null -> closeMenu()
                showAdvanced -> showAdvanced = false
                else -> requestDismiss()
            }
        },
        onClosed = onDismiss,
        overlay = { rootTop ->
            menu?.let { open ->
                EditorMenuOverlay(
                    menu = open, header = headerBounds, rootTop = rootTop, projects = projectChoices,
                    projectId = projectId, priority = priority,
                    destructiveLabel = initialTask?.let { if (isSingleOccurrence) "跳过本次" else "删除任务" },
                    onClose = ::closeMenu,
                    onProject = { item ->
                        if (projectId != item.id) {
                            projectId = item.id
                            updateTagIds(taskTagsForProject(tagIds, item))
                            kanbanStatus = taskKanbanForProject(kanbanStatus, kanbanStatuses, item.id)
                        }
                    },
                    onPriority = { priority = it }, onAdvanced = {
                        if (mode == TaskDetailMode.Peek) mode = TaskDetailMode.Read
                        showAdvanced = true
                    },
                    onDelete = { showDeleteConfirmation = true },
                )
            }
        },
    ) { fillDocument, editReveal ->
        val saveReveal = if (editing && !saveAlreadyVisible) editReveal else 1f
        if (showAdvanced) {
            QhTaskEditorAdvancedHeader(
                isSingleOccurrence = isSingleOccurrence,
                saving = saving,
                onBack = { showAdvanced = false },
            )
        } else {
            QhTaskEditorHeader(
                selectedProjectLabel = selectedProjectLabel,
                priority = priority,
                saving = saving,
                menu = menu, anchorFocus = anchorFocus,
                onBoundsChange = { headerBounds = it },
                onMenuChange = { if (it == null) closeMenu() else menu = it },
                closeLabel = if (editing) "返回编辑" else "关闭任务详情",
                onClose = { if (menu != null) closeMenu() else requestDismiss() },
            )
        }
        if (actionsAtTop && showSave) Box(Modifier.qhRevealHeight(saveReveal)) { saveAction() }
        if (showAdvanced) {
            QhTaskEditorAdvancedContent(
                modifier = Modifier.weight(1f, fill = false),
                initialTask = initialTask,
                isSingleOccurrence = isSingleOccurrence,
                categoryChoices = categoryChoices,
                selectedCategoryLabel = selectedCategoryLabel,
                parentLabel = parentLabel,
                parentChoices = parentChoices,
                parentMenuExpanded = parentMenuExpanded,
                categoryMenuExpanded = categoryMenuExpanded,
                kanbanMenuExpanded = kanbanMenuExpanded,
                kanbanStatus = kanbanStatus,
                kanbanStatuses = kanbanStatuses,
                projectId = projectId,
                endDate = endDate,
                endTime = endTime,
                validDateRange = validDateRange,
                reminderTimesJson = reminderTimesJson,
                onCategoryMenuChange = { categoryMenuExpanded = it },
                onSelectCategory = { category = it; categoryMenuExpanded = false },
                onParentMenuChange = { parentMenuExpanded = it },
                onSelectParent = { parentId = it; parentMenuExpanded = false },
                onKanbanMenuChange = { kanbanMenuExpanded = it },
                onSelectKanban = { kanbanStatus = it; kanbanMenuExpanded = false },
                onPickEndDate = {
                    showEndDatePicker = true
                },
                onPickEndTime = {
                    showEndTimePicker = true
                },
                onClearEnd = { endDate = ""; endTime = "" },
                onRemoveReminder = { index ->
                    reminderTimesJson = removeReminderTimeAt(reminderTimesJson, index)
                },
                onAddReminder = {
                    showReminderTimePicker = true
                },
                url = url,
                onUrlChange = { url = it.take(2000) },
                onDelete = { showDeleteConfirmation = true },
            )
        } else {
            QhCaretDocument(
                modifier = Modifier.weight(1f, fill = fillDocument).fillMaxWidth(),
                scrollable = mode != TaskDetailMode.Peek,
                revealCaret = !editing || editReveal > 0f,
                contentModifier = Modifier.testTag("editor-document").padding(horizontal = 18.dp, vertical = 4.dp),
            ) { viewport ->
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Top) {
                    QhTaskDetailText(TaskTextPart.Title, title, editing,
                        requestedCaret = caret.takeIf { focusPart == TaskTextPart.Title },
                        viewport = viewport,
                        style = MaterialTheme.typography.titleLarge, cursorColor = cursorColor,
                        onChange = { title = it }, onOpen = { edit(TaskTextPart.Title, it) },
                        onFocusHandled = { focusPart = null }, modifier = Modifier.weight(1f))
                    if (initialTask != null) Checkbox(checked = completed, onCheckedChange = { completed = it },
                        modifier = Modifier.semantics { contentDescription = "标记完成" })
                }
                QhTaskDetailText(TaskTextPart.Note, note, editing,
                    requestedCaret = caret.takeIf { focusPart == TaskTextPart.Note },
                    viewport = viewport,
                    style = MaterialTheme.typography.bodyLarge, cursorColor = cursorColor,
                    onChange = { note = it }, onOpen = { edit(TaskTextPart.Note, it) },
                    onFocusHandled = { focusPart = null })
                for (slot in order) when (slot) {
                    "checklist" -> {
                        checklistItems.forEach { item ->
                            QhTaskEditorChecklistRow(
                                item = item,
                                editable = editing,
                                autoFocus = false,
                                onFocused = {},
                                onChange = { value ->
                                    updateChecklist(
                                        checklistItems.map {
                                            if (it.id == item.id) it.copy(title = value.take(300)) else it
                                        },
                                    )
                                },
                                onToggle = { checked ->
                                    updateChecklist(
                                        checklistItems.map {
                                            if (it.id == item.id) it.copy(completed = checked) else it
                                        },
                                    )
                                },
                                onRemove = {
                                    updateChecklist(checklistItems.filterNot { it.id == item.id })
                                },
                            )
                        }
                    }
                    "tags" -> if (tagIds.isNotEmpty()) {
                        FlowRow(
                            horizontalArrangement = Arrangement.spacedBy(6.dp),
                            verticalArrangement = Arrangement.spacedBy(4.dp),
                        ) {
                            val selectedTags = selectedProject?.tags.orEmpty()
                            tagIds.forEach { tagId ->
                                val name = selectedTags.firstOrNull { it.id == tagId }?.name ?: tagId
                                CategoryChip("#$name", true) {
                                    if (editing) updateTagIds(tagIds - tagId) else showTagPicker = true
                                }
                            }
                        }
                    }
                }
                Spacer(Modifier.height(8.dp))
            }
        }
        if (!showAdvanced) {
            FlowRow(
                modifier = Modifier.fillMaxWidth().padding(horizontal = QhSpacing.md, vertical = QhSpacing.xxs),
                verticalArrangement = Arrangement.spacedBy(QhSpacing.xxs),
            ) {
                for (slot in order) when (slot) {
                    "schedule" -> {
                        TaskToolButton(Icons.Filled.CalendarMonth, "设置日期",
                            active = date.isNotBlank(), value = shortEditorDate(date)) { showStartDatePicker = true }
                        TaskToolButton(Icons.Filled.AccessTime, "设置时间",
                            active = time.isNotBlank(), value = time) {
                            if (date.isBlank()) date = Task.today()
                            showStartTimePicker = true
                        }
                        TaskToolButton(Icons.AutoMirrored.Filled.EventNote, "截止日",
                            active = deadlineDate.isNotBlank(),
                            value = if (deadlineDate.isBlank()) "" else "截止 ${shortEditorDate(deadlineDate)}") {
                            showDeadlinePicker = true
                        }
                        if (!isSingleOccurrence) TaskToolButton(Icons.Filled.Repeat, "重复设置",
                            active = repeatEnabled, value = if (repeatEnabled) currentRepeatLabel else "") {
                            showRepeatSettings = true
                        }
                    }
                    "checklist" -> TaskToolButton(Icons.Filled.Checklist, "添加待办",
                        modifier = Modifier.testTag("editor-add-checklist"),
                        value = if (checklistItems.isEmpty()) "" else checklistItems.size.toString(),
                        onClick = { showChecklistEditor = true })
                    "tags" -> TaskToolButton(Icons.Filled.Sell, "选择标签",
                        active = tagIds.isNotEmpty(), onClick = { showTagPicker = true })
                }
            }
        }
        if (!actionsAtTop && showSave) Box(Modifier.qhRevealHeight(saveReveal)) { saveAction() }
    }

    if (showRepeatSettings) {
        RepeatSettingsSheet(
            currentJson = repeatJson,
            baseDate = date.ifBlank { defaultDueDate.ifBlank { Task.today() } },
            onDismiss = { showRepeatSettings = false },
            onApply = {
                repeatJson = it
                showRepeatSettings = false
            },
        )
    }

    if (showChecklistEditor) {
        QuickChecklistSheet(
            initialItems = checklistItems,
            onDismiss = { showChecklistEditor = false },
            onApply = { updateChecklist(it); showChecklistEditor = false },
        )
    }
    if (showTagPicker) {
        QhTaskEditorTagDialog(
            project = selectedProject,
            selectedIds = tagIds,
            onDismiss = { showTagPicker = false },
            onToggle = { id ->
                updateTagIds(if (id in tagIds) tagIds - id else tagIds + id)
            },
            onCreate = { name ->
                val project = selectedProject ?: return@QhTaskEditorTagDialog
                val existing = project.tags.firstOrNull { it.name.equals(name, ignoreCase = true) }
                val tag = existing ?: ProjectTag(name = name)
                if (existing == null) onProjectTagsChanged(project.id, project.tags + tag)
                updateTagIds((tagIds + tag.id).distinct())
            },
        )
    }
    QhTaskEditorDatePicker(
        visible = showStartDatePicker,
        selectedDate = date,
        fallbackDate = defaultDueDate,
        title = "选择日期",
        fallbackWhenInvalid = true,
        onSelect = {
            date = it.toString()
            showStartDatePicker = false
        },
        onDismiss = { showStartDatePicker = false },
        onClear = {
            date = ""
            time = ""
        },
    )
    QhTaskEditorDatePicker(
        visible = showDeadlinePicker,
        selectedDate = deadlineDate,
        fallbackDate = date,
        title = "选择截止日",
        onSelect = {
            deadlineDate = it.toString()
            showDeadlinePicker = false
        },
        onDismiss = { showDeadlinePicker = false },
        onClear = {
            deadlineDate = ""
            showDeadlinePicker = false
        },
    )
    QhTaskEditorTimePicker(
        visible = showStartTimePicker,
        selectedTime = time,
        fallbackHour = 9,
        fallbackMinute = 0,
        onSelect = { hour, minute ->
            time = "%02d:%02d".format(hour, minute)
            showStartTimePicker = false
        },
        onDismiss = { showStartTimePicker = false },
    )
    QhTaskEditorDatePicker(
        visible = showEndDatePicker,
        selectedDate = endDate,
        fallbackDate = date.ifBlank { defaultDueDate },
        title = "选择结束日期",
        onSelect = {
            endDate = it.toString()
            showEndDatePicker = false
        },
        onDismiss = { showEndDatePicker = false },
        onClear = {
            endDate = ""
            endTime = ""
        },
    )
    QhTaskEditorTimePicker(
        visible = showEndTimePicker,
        selectedTime = endTime,
        fallbackHour = 17,
        fallbackMinute = 0,
        title = "选择结束时间",
        onSelect = { hour, minute ->
            endTime = "%02d:%02d".format(hour, minute)
            showEndTimePicker = false
        },
        onDismiss = { showEndTimePicker = false },
    )
    QhTaskEditorTimePicker(
        visible = showReminderTimePicker,
        selectedTime = time,
        fallbackHour = 9,
        fallbackMinute = 0,
        title = "提醒时间",
        onSelect = { hour, minute ->
            reminderTimesJson = appendReminderTime(
                reminderTimesJson,
                "%02d:%02d".format(hour, minute),
            )
            showReminderTimePicker = false
        },
        onDismiss = { showReminderTimePicker = false },
    )
    if (showDeleteConfirmation && initialTask != null) {
        AlertDialog(
            onDismissRequest = { showDeleteConfirmation = false },
            title = {
                Text(
                    when {
                        isSingleOccurrence -> "跳过本次？"
                        isRepeatSeries -> "删除重复系列？"
                        else -> "删除任务？"
                    },
                )
            },
            text = {
                Text(
                    when {
                        isSingleOccurrence -> "这只会跳过当前日期的一次重复任务，其他日期不受影响。"
                        isRepeatSeries -> "这会删除整个重复系列，其他日期也不会再出现。"
                        else -> "删除后会从本机列表移除；已同步的任务会在下次同步时从云端清单移除。"
                    },
                )
            },
            confirmButton = {
                TextButton(onClick = { showDeleteConfirmation = false; onDelete(initialTask) }) {
                    Text(if (isSingleOccurrence) "跳过本次" else "删除", color = HighRed)
                }
            },
            dismissButton = {
                TextButton(onClick = { showDeleteConfirmation = false }) { Text("取消") }
            },
        )
    }
    if (showDiscardConfirmation) {
        AlertDialog(
            onDismissRequest = { showDiscardConfirmation = false },
            title = { Text("放弃未保存的修改？") },
            text = { Text("当前编辑内容还没有保存，关闭后会丢失。") },
            confirmButton = {
                TextButton(onClick = {
                    showDiscardConfirmation = false
                    closing = true
                }) { Text("放弃修改", color = HighRed) }
            },
            dismissButton = {
                TextButton(onClick = { showDiscardConfirmation = false }) { Text("继续编辑") }
            },
        )
    }
}
private fun shortEditorDate(raw: String): String {
    if (raw.isBlank()) return ""
    val date = runCatching { LocalDate.parse(raw) }.getOrNull() ?: return raw
    val today = LocalDate.now()
    return when (date) {
        today -> "今天"
        today.plusDays(1) -> "明天"
        else -> date.format(DateTimeFormatter.ofPattern(if (date.year == today.year) "M月d日" else "yyyy年M月d日", Locale.CHINA))
    }
}
