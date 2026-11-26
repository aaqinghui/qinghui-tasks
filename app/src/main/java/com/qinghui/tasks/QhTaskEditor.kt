package com.qinghui.tasks

import com.qinghui.tasks.design.QhSpacing
import androidx.compose.foundation.layout.BoxWithConstraints
import com.qinghui.tasks.appearance.QhAppearanceScene
import com.qinghui.tasks.appearance.QhLayout
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhLayout
import com.qinghui.tasks.appearance.qhOrder
import com.qinghui.tasks.appearance.qhStyle
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import com.qinghui.tasks.design.QhIcons as Icons
import com.qinghui.tasks.design.QhAlertDialog as AlertDialog
import com.qinghui.tasks.design.QhCheckbox as Checkbox
import com.qinghui.tasks.design.QhDatePickerDialog
import com.qinghui.tasks.design.QhDropdownMenu as DropdownMenu
import com.qinghui.tasks.design.QhDropdownMenuItem as DropdownMenuItem
import com.qinghui.tasks.design.QhFilterChip as FilterChip
import com.qinghui.tasks.design.QhHorizontalDivider as HorizontalDivider
import com.qinghui.tasks.design.QhIcon as Icon
import com.qinghui.tasks.design.QhIconButton as IconButton
import com.qinghui.tasks.design.QhButton
import androidx.compose.material3.MaterialTheme
import com.qinghui.tasks.design.QhOutlinedTextField as OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import com.qinghui.tasks.design.QhTextButton as TextButton
import com.qinghui.tasks.design.QhTimePickerDialog
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.design.qhReadableContentColor
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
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
    var checklistItems by remember(initialTask?.id) {
        mutableStateOf(
            TaskChecklistItems.decode(
                initialTask?.checklistItemsJson ?: defaultChecklistItemsJson,
            ),
        )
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
    var pendingChecklistFocusId by remember { mutableStateOf<String?>(null) }
    var showDeadlinePicker by remember { mutableStateOf(false) }
    var showStartDatePicker by remember { mutableStateOf(false) }
    var showStartTimePicker by remember { mutableStateOf(false) }
    var showEndDatePicker by remember { mutableStateOf(false) }
    var showEndTimePicker by remember { mutableStateOf(false) }
    var showReminderTimePicker by remember { mutableStateOf(false) }

    val titleFocusRequester = remember { FocusRequester() }
    LaunchedEffect(initialTask?.id) {
        if (initialTask == null) titleFocusRequester.requestFocus()
    }

    val tagIds = remember(tagIdsJson) { TaskTagIds.decode(tagIdsJson) }
    fun updateChecklist(items: List<TaskChecklistItem>) {
        checklistItems = items
    }
    fun updateTagIds(ids: List<String>) {
        tagIdsJson = TaskTagIds.encode(ids)
    }
    fun addChecklistItem() {
        val item = TaskChecklistItem(title = "")
        updateChecklist(checklistItems + item)
        pendingChecklistFocusId = item.id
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
    val editorDateLabel = editorDateLabel(date)
    val timeLabel = if (time.isBlank()) "设时间" else time
    fun draftSignature(): String = listOf(
        title,
        note,
        checklistItems.joinToString("|") { "${it.id}:${it.title}:${it.completed}" },
        tagIdsJson,
        date,
        deadlineDate,
        time,
        endDate,
        endTime,
        url,
        reminderTimesJson,
        repeatJson,
        parentId,
        priority.name,
        category,
        kanbanStatus,
        projectId,
        completed.toString(),
    ).joinToString("\u0001")
    val originalSignature = remember(initialTask?.id) { draftSignature() }
    fun requestDismiss() {
        if (saving) return
        if (draftSignature() != originalSignature) showDiscardConfirmation = true else onDismiss()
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
    Dialog(
        onDismissRequest = {
            if (showAdvanced) showAdvanced = false else requestDismiss()
        },
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        BoxWithConstraints(
            Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.28f)),
            contentAlignment = Alignment.BottomCenter,
        ) {
            Surface(
                modifier = Modifier.fillMaxWidth().heightIn(max = maxHeight * 0.95f)
                    .imePadding().navigationBarsPadding(),
                shape = RoundedCornerShape(topStart = corner, topEnd = corner),
                color = sheetStyle.accent?.soft ?: Surface,
                tonalElevation = 0.dp,
            ) {
                Column(Modifier.fillMaxWidth()) {
                    Box(
                        Modifier.fillMaxWidth().padding(top = 8.dp, bottom = 2.dp),
                        contentAlignment = Alignment.Center,
                    ) {
                        Box(
                            Modifier.width(36.dp).height(4.dp)
                                .clip(RoundedCornerShape(2.dp))
                                .background(Line),
                        )
                    }
                    if (showAdvanced) {
                        QhTaskEditorAdvancedHeader(
                            isSingleOccurrence = isSingleOccurrence,
                            saving = saving,
                            onBack = { showAdvanced = false },
                        )
                    } else {
                        QhTaskEditorHeader(
                            selectedProjectLabel = selectedProjectLabel,
                            projects = projectChoices,
                            priority = priority,
                            saving = saving,
                            onClose = ::requestDismiss,
                            onProjectSelected = { item ->
                                if (projectId != item.id) {
                                    projectId = item.id
                                    updateTagIds(taskTagsForProject(tagIds, item))
                                    kanbanStatus = taskKanbanForProject(kanbanStatus, kanbanStatuses, item.id)
                                }
                            },
                            onPrioritySelected = { priority = it },
                            onAdvanced = { showAdvanced = true },
                        )
                    }
                    if (actionsAtTop) saveAction()
                    if (showAdvanced) {
                        QhTaskEditorAdvancedContent(
                            modifier = Modifier.weight(1f),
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
                        Column(
                            Modifier.weight(1f, fill = false).fillMaxWidth().verticalScroll(rememberScrollState())
                                .padding(horizontal = 18.dp, vertical = 4.dp),
                        ) {
                            BasicTextField(
                                value = title,
                                onValueChange = { title = it.take(200) },
                                modifier = Modifier.fillMaxWidth().padding(vertical = inputStyle.space(6.dp))
                                    .focusRequester(titleFocusRequester)
                                    .testTag("editor-title"),
                                textStyle = MaterialTheme.typography.titleLarge.copy(color = Ink),
                                cursorBrush = SolidColor(inputStyle.accent?.emphasis ?: Blue),
                                minLines = 1,
                                maxLines = 4,
                                decorationBox = { innerTextField ->
                                    Box(Modifier.fillMaxWidth()) {
                                        if (title.isBlank()) {
                                            Text(
                                                "准备做什么？",
                                                color = MutedStrong,
                                                style = MaterialTheme.typography.titleLarge,
                                            )
                                        }
                                        innerTextField()
                                    }
                                },
                            )
                            BasicTextField(
                                value = note,
                                onValueChange = { note = it.take(1000) },
                                modifier = Modifier.fillMaxWidth().padding(vertical = inputStyle.space(6.dp)),
                                textStyle = MaterialTheme.typography.bodyMedium.copy(color = Ink),
                                cursorBrush = SolidColor(inputStyle.accent?.emphasis ?: Blue),
                                minLines = 2,
                                maxLines = 5,
                                decorationBox = { innerTextField ->
                                    Box(Modifier.fillMaxWidth().heightIn(min = 42.dp)) {
                                        if (note.isBlank()) {
                                            Text("描述（可选）", color = MutedStrong, style = MaterialTheme.typography.bodyMedium)
                                        }
                                        innerTextField()
                                    }
                                },
                            )
                            order.forEach { slot ->
                                androidx.compose.runtime.key(slot) {
                                    when (slot) {
                                        "checklist" -> {
                                            TextButton(onClick = ::addChecklistItem, modifier = Modifier.testTag("editor-add-checklist")) {
                                                Icon(Icons.Filled.Checklist, contentDescription = null)
                                                Spacer(Modifier.width(QhSpacing.xs))
                                                Text(if (checklistItems.isEmpty()) "待办" else "待办 ${checklistItems.size}")
                                            }
                                            checklistItems.forEach { item ->
                                                QhTaskEditorChecklistRow(
                                                    item = item,
                                                    autoFocus = pendingChecklistFocusId == item.id,
                                                    onFocused = { pendingChecklistFocusId = null },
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
                                        "schedule" -> {
                                            DateAndCompletionRow(
                                                completed = completed,
                                                canToggleCompletion = initialTask != null,
                                                date = date,
                                                time = time,
                                                dateLabel = editorDateLabel,
                                                timeLabel = timeLabel,
                                                onCompletedChange = { completed = it },
                                                onPickDate = {
                                                    showStartDatePicker = true
                                                },
                                                onPickTime = {
                                                    if (date.isBlank()) date = Task.today()
                                                    showStartTimePicker = true
                                                },
                                            )
                                            FlowRow(
                                                modifier = Modifier.fillMaxWidth().padding(top = 6.dp),
                                                horizontalArrangement = Arrangement.spacedBy(8.dp),
                                                verticalArrangement = Arrangement.spacedBy(8.dp),
                                            ) {
                                                QuickAddActionChip(
                                                    label = if (deadlineDate.isBlank()) "截止日" else "截止 ${editorDateLabel(deadlineDate)}",
                                                    selected = deadlineDate.isNotBlank(),
                                                    icon = Icons.Filled.CalendarMonth,
                                                    onClick = { showDeadlinePicker = true },
                                                )
                                                if (!isSingleOccurrence) {
                                                    QuickAddActionChip(
                                                        label = currentRepeatLabel,
                                                        selected = repeatEnabled,
                                                        icon = Icons.Filled.Repeat,
                                                        onClick = { showRepeatSettings = true },
                                                    )
                                                }
                                            }
                                        }
                                        "tags" -> {
                                            TextButton(onClick = { showTagPicker = true }) {
                                                Icon(Icons.Filled.Sell, contentDescription = null)
                                                Spacer(Modifier.width(QhSpacing.xs))
                                                Text(if (tagIds.isEmpty()) "标签" else "标签 ${tagIds.size}")
                                            }
                                            FlowRow(
                                                horizontalArrangement = Arrangement.spacedBy(6.dp),
                                                verticalArrangement = Arrangement.spacedBy(4.dp),
                                            ) {
                                                val selectedTags = selectedProject?.tags.orEmpty()
                                                tagIds.forEach { tagId ->
                                                    val name = selectedTags.firstOrNull { it.id == tagId }?.name ?: tagId
                                                    CategoryChip("#$name", true) {
                                                        updateTagIds(tagIds - tagId)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            Spacer(Modifier.height(8.dp))
                        }
                    }
                    if (!actionsAtTop) saveAction()
                }
            }
        }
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
                    onDismiss()
                }) { Text("放弃修改", color = HighRed) }
            },
            dismissButton = {
                TextButton(onClick = { showDiscardConfirmation = false }) { Text("继续编辑") }
            },
        )
    }
}
private fun editorDateLabel(date: String): String {
    if (date.isBlank()) return "设日期"
    val parsed = runCatching { LocalDate.parse(date) }.getOrNull() ?: return date
    val label = parsed.format(DateTimeFormatter.ofPattern("M月d日 EEEE", Locale.CHINA))
    return if (date == Task.today()) "今天, $label" else label
}

@Composable
private fun DateAndCompletionRow(
    completed: Boolean,
    canToggleCompletion: Boolean,
    date: String,
    time: String,
    dateLabel: String,
    timeLabel: String,
    onCompletedChange: (Boolean) -> Unit,
    onPickDate: () -> Unit,
    onPickTime: () -> Unit,
) {
    Row(
        Modifier.fillMaxWidth().padding(vertical = 2.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Checkbox(
            checked = completed,
            onCheckedChange = onCompletedChange,
            enabled = canToggleCompletion,
        )
        Spacer(Modifier.width(4.dp))
        DateTimePill(
            icon = Icons.Filled.CalendarMonth,
            label = dateLabel,
            selected = date.isNotBlank(),
            muted = completed,
            onClick = onPickDate,
            modifier = Modifier.weight(1f),
        )
        Spacer(Modifier.width(8.dp))
        DateTimePill(
            icon = Icons.Filled.AccessTime,
            label = timeLabel,
            selected = time.isNotBlank(),
            muted = completed,
            onClick = onPickTime,
            modifier = Modifier.width(108.dp),
        )
    }
}

@Composable
private fun DateTimePill(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    label: String,
    selected: Boolean,
    muted: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val background = if (selected) BlueSoft else ControlSurface
    val foreground = qhReadableContentColor(if (selected && !muted) BluePressed else MutedStrong, background)
    Surface(
        modifier = modifier.heightIn(min = 48.dp).clip(RoundedCornerShape(12.dp)).clickable(onClick = onClick),
        color = background,
        shape = RoundedCornerShape(12.dp),
    ) {
        Row(
            Modifier.fillMaxWidth().padding(horizontal = 10.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            Icon(
                icon,
                contentDescription = null,
                tint = foreground,
                modifier = Modifier.size(17.dp),
            )
            Text(
                label,
                color = foreground,
                style = MaterialTheme.typography.labelLarge,
                maxLines = 2,
            )
        }
    }
}
