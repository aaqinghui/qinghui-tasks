package com.qinghui.tasks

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
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.AccessTime
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.CalendarMonth
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Checklist
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Flag
import androidx.compose.material.icons.filled.FolderOpen
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.filled.Repeat
import androidx.compose.material.icons.filled.Sell
import com.qinghui.tasks.design.QhAlertDialog as AlertDialog
import com.qinghui.tasks.design.QhCheckbox as Checkbox
import com.qinghui.tasks.design.QhDatePickerDialog
import com.qinghui.tasks.design.QhDropdownMenu as DropdownMenu
import com.qinghui.tasks.design.QhDropdownMenuItem as DropdownMenuItem
import com.qinghui.tasks.design.QhFilterChip as FilterChip
import com.qinghui.tasks.design.QhHorizontalDivider as HorizontalDivider
import com.qinghui.tasks.design.QhIcon as Icon
import com.qinghui.tasks.design.QhIconButton as IconButton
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
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.qinghui.tasks.data.ProjectTag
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

internal data class TaskEditorResult(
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
)

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun TaskEditorSheet(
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
    defaultReminderTimesJson: String,
    onDismiss: () -> Unit,
    onProjectTagsChanged: (String, List<ProjectTag>) -> Unit,
    onSave: (TaskEditorResult) -> Unit,
    onDelete: (Task) -> Unit,
) {
    var title by rememberSaveable(initialTask?.id) { mutableStateOf(initialTask?.title ?: initialTitle) }
    var note by rememberSaveable(initialTask?.id) { mutableStateOf(initialTask?.note ?: initialNote) }
    var checklistItems by remember(initialTask?.id) {
        mutableStateOf(TaskChecklistItems.decode(initialTask?.checklistItemsJson.orEmpty()))
    }
    var tagIdsJson by rememberSaveable(initialTask?.id) {
        mutableStateOf(initialTask?.tagIdsJson ?: defaultTagIdsJson)
    }
    var date by rememberSaveable(initialTask?.id) { mutableStateOf(initialTask?.dueDate ?: defaultDueDate) }
    var time by rememberSaveable(initialTask?.id) { mutableStateOf(initialTask?.dueTime ?: defaultDueTime) }
    var endDate by rememberSaveable(initialTask?.id) { mutableStateOf(initialTask?.endDate.orEmpty()) }
    var endTime by rememberSaveable(initialTask?.id) { mutableStateOf(initialTask?.endTime.orEmpty()) }
    var url by rememberSaveable(initialTask?.id) { mutableStateOf(initialTask?.url.orEmpty()) }
    var reminderTimesJson by rememberSaveable(initialTask?.id) {
        mutableStateOf(initialTask?.reminderTimesJson ?: defaultReminderTimesJson)
    }
    var repeatJson by rememberSaveable(initialTask?.id) { mutableStateOf(initialTask?.repeatJson.orEmpty()) }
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
            TaskEditorResult(
                title = title,
                note = note,
                date = date,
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

    Dialog(
        onDismissRequest = {
            if (showAdvanced) showAdvanced = false else requestDismiss()
        },
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        Box(
            Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.28f)),
            contentAlignment = Alignment.BottomCenter,
        ) {
            Surface(
                modifier = Modifier.fillMaxWidth().fillMaxHeight(0.95f).imePadding(),
                shape = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp),
                color = themeTintedSurface(0.5f),
                tonalElevation = 0.dp,
            ) {
                Column(Modifier.fillMaxSize()) {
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
                        AdvancedHeader(
                            isSingleOccurrence = isSingleOccurrence,
                            saving = saving,
                            onBack = { showAdvanced = false },
                            onSave = ::save,
                        )
                    } else {
                        EditorHeader(
                            selectedProjectLabel = selectedProjectLabel,
                            projects = projectChoices,
                            projectId = projectId,
                            priority = priority,
                            titleReady = title.isNotBlank(),
                            saving = saving,
                            onClose = ::requestDismiss,
                            onProjectSelected = { item ->
                                projectId = item.id
                                val availableIds = item.tags.mapTo(mutableSetOf()) { it.id }
                                updateTagIds(tagIds.filter { it in availableIds })
                            },
                            onPrioritySelected = { priority = it },
                            onSave = ::save,
                            onAdvanced = { showAdvanced = true },
                        )
                    }
                    HorizontalDivider(color = Line)
                    if (showAdvanced) {
                        AdvancedEditorContent(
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
                            Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState())
                                .padding(horizontal = 18.dp, vertical = 4.dp),
                        ) {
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
                            if (!isSingleOccurrence) {
                                FlowRow(
                                    modifier = Modifier.fillMaxWidth().padding(top = 6.dp),
                                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                                    verticalArrangement = Arrangement.spacedBy(8.dp),
                                ) {
                                    QuickAddActionChip(
                                        label = currentRepeatLabel,
                                        selected = repeatEnabled,
                                        icon = Icons.Filled.Repeat,
                                        onClick = { showRepeatSettings = true },
                                    )
                                }
                            }
                            BasicTextField(
                                value = title,
                                onValueChange = { title = it.take(200) },
                                modifier = Modifier.fillMaxWidth().padding(vertical = 6.dp)
                                    .focusRequester(titleFocusRequester)
                                    .testTag("editor-title"),
                                textStyle = MaterialTheme.typography.titleLarge.copy(color = Ink),
                                cursorBrush = SolidColor(Blue),
                                minLines = 1,
                                maxLines = 4,
                                decorationBox = { innerTextField ->
                                    Box(Modifier.fillMaxWidth()) {
                                        if (title.isBlank()) {
                                            Text(
                                                "准备做什么？",
                                                color = Muted,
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
                                modifier = Modifier.fillMaxWidth().padding(vertical = 6.dp),
                                textStyle = MaterialTheme.typography.bodyMedium.copy(color = Ink),
                                cursorBrush = SolidColor(Blue),
                                minLines = 2,
                                maxLines = 5,
                                decorationBox = { innerTextField ->
                                    Box(Modifier.fillMaxWidth().heightIn(min = 42.dp)) {
                                        if (note.isBlank()) {
                                            Text("描述（可选）", color = Muted, style = MaterialTheme.typography.bodyMedium)
                                        }
                                        innerTextField()
                                    }
                                },
                            )
                            if (checklistItems.isNotEmpty()) {
                                Spacer(Modifier.height(6.dp))
                                checklistItems.forEach { item ->
                                    ChecklistItemEditorRow(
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
                            if (tagIds.isNotEmpty()) {
                                Spacer(Modifier.height(8.dp))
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
                            Spacer(Modifier.height(8.dp))
                        }
                        EditorToolbar(
                            tagCount = tagIds.size,
                            checklistCount = checklistItems.size,
                            onTagClick = { showTagPicker = true },
                            onChecklistClick = ::addChecklistItem,
                        )
                    }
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
        TagPickerDialog(
            project = selectedProject,
            selectedIds = tagIds,
            onDismiss = { showTagPicker = false },
            onToggle = { id ->
                updateTagIds(if (id in tagIds) tagIds - id else tagIds + id)
            },
            onCreate = { name ->
                val project = selectedProject ?: return@TagPickerDialog
                val existing = project.tags.firstOrNull { it.name.equals(name, ignoreCase = true) }
                val tag = existing ?: ProjectTag(name = name)
                if (existing == null) onProjectTagsChanged(project.id, project.tags + tag)
                updateTagIds((tagIds + tag.id).distinct())
            },
        )
    }
    if (showStartDatePicker) {
        val initial = runCatching { LocalDate.parse(date) }
            .getOrElse { runCatching { LocalDate.parse(defaultDueDate) }.getOrElse { LocalDate.now() } }
        QhDatePickerDialog(
            initialDate = initial,
            onSelect = {
                date = it.toString()
                showStartDatePicker = false
            },
            onDismiss = { showStartDatePicker = false },
            title = "选择日期",
            allowClear = date.isNotBlank(),
            onClear = {
                date = ""
                time = ""
            },
        )
    }
    if (showStartTimePicker) {
        val pieces = time.split(":")
        QhTimePickerDialog(
            initialHour = pieces.getOrNull(0)?.toIntOrNull() ?: 9,
            initialMinute = pieces.getOrNull(1)?.toIntOrNull() ?: 0,
            onSelect = { hour, minute ->
                time = "%02d:%02d".format(hour, minute)
                showStartTimePicker = false
            },
            onDismiss = { showStartTimePicker = false },
        )
    }
    if (showEndDatePicker) {
        val fallbackDate = endDate.ifBlank { date.ifBlank { defaultDueDate } }
        val initial = runCatching { LocalDate.parse(fallbackDate) }.getOrElse { LocalDate.now() }
        QhDatePickerDialog(
            initialDate = initial,
            onSelect = {
                endDate = it.toString()
                showEndDatePicker = false
            },
            onDismiss = { showEndDatePicker = false },
            title = "选择结束日期",
            allowClear = endDate.isNotBlank(),
            onClear = {
                endDate = ""
                endTime = ""
            },
        )
    }
    if (showEndTimePicker) {
        val pieces = endTime.split(":")
        QhTimePickerDialog(
            initialHour = pieces.getOrNull(0)?.toIntOrNull() ?: 17,
            initialMinute = pieces.getOrNull(1)?.toIntOrNull() ?: 0,
            onSelect = { hour, minute ->
                endTime = "%02d:%02d".format(hour, minute)
                showEndTimePicker = false
            },
            onDismiss = { showEndTimePicker = false },
            title = "选择结束时间",
        )
    }
    if (showReminderTimePicker) {
        val pieces = time.split(":")
        QhTimePickerDialog(
            initialHour = pieces.getOrNull(0)?.toIntOrNull() ?: 9,
            initialMinute = pieces.getOrNull(1)?.toIntOrNull() ?: 0,
            onSelect = { hour, minute ->
                reminderTimesJson = appendReminderTime(
                    reminderTimesJson,
                    "%02d:%02d".format(hour, minute),
                )
                showReminderTimePicker = false
            },
            onDismiss = { showReminderTimePicker = false },
            title = "提醒时间",
        )
    }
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
private fun priorityTint(priority: TaskPriority): Color = when (priority) {
    TaskPriority.HIGH -> HighRed
    TaskPriority.MEDIUM -> Amber
    TaskPriority.LOW -> Blue
    TaskPriority.NONE -> Muted
}

@Composable
private fun EditorHeader(
    selectedProjectLabel: String,
    projects: List<TaskProject>,
    projectId: String,
    priority: TaskPriority,
    titleReady: Boolean,
    saving: Boolean,
    onClose: () -> Unit,
    onProjectSelected: (TaskProject) -> Unit,
    onPrioritySelected: (TaskPriority) -> Unit,
    onSave: () -> Unit,
    onAdvanced: () -> Unit,
) {
    var projectExpanded by remember { mutableStateOf(false) }
    var priorityExpanded by remember { mutableStateOf(false) }
    Row(
        Modifier.fillMaxWidth().padding(horizontal = 2.dp, vertical = 2.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        IconButton(onClick = onClose, enabled = !saving) {
            Icon(Icons.Filled.Close, contentDescription = "关闭编辑", tint = MutedStrong)
        }
        Box(Modifier.weight(1f)) {
            Surface(
                modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                    .clickable { projectExpanded = true },
                color = Color.Transparent,
            ) {
                Row(
                    Modifier.padding(horizontal = 4.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Icon(Icons.Filled.FolderOpen, contentDescription = null, tint = MutedStrong, modifier = Modifier.size(19.dp))
                    Spacer(Modifier.width(7.dp))
                    Text(
                        selectedProjectLabel,
                        color = Ink,
                        style = MaterialTheme.typography.titleMedium,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Icon(Icons.Filled.KeyboardArrowDown, contentDescription = null, tint = Muted, modifier = Modifier.size(18.dp))
                }
            }
            DropdownMenu(expanded = projectExpanded, onDismissRequest = { projectExpanded = false }) {
                projects.forEach { item ->
                    DropdownMenuItem(
                        text = { Text(projectDisplayName(item)) },
                        onClick = {
                            onProjectSelected(item)
                            projectExpanded = false
                        },
                    )
                }
            }
        }
        Box {
            IconButton(onClick = { priorityExpanded = true }) {
                Icon(
                    Icons.Filled.Flag,
                    contentDescription = "优先级 ${priority.label}",
                    tint = priorityTint(priority),
                )
            }
            DropdownMenu(expanded = priorityExpanded, onDismissRequest = { priorityExpanded = false }) {
                TaskPriority.entries.forEach { item ->
                    DropdownMenuItem(
                        text = { Text(item.label, color = priorityTint(item)) },
                        onClick = {
                            onPrioritySelected(item)
                            priorityExpanded = false
                        },
                    )
                }
            }
        }
        IconButton(onClick = onSave, enabled = titleReady && !saving) {
            Icon(
                Icons.Filled.CheckCircle,
                contentDescription = "保存任务",
                tint = if (titleReady && !saving) Blue else Muted,
            )
        }
        IconButton(onClick = onAdvanced) {
            Icon(Icons.Filled.MoreVert, contentDescription = "更多设置", tint = Ink)
        }
    }
}

@Composable
private fun AdvancedHeader(
    isSingleOccurrence: Boolean,
    saving: Boolean,
    onBack: () -> Unit,
    onSave: () -> Unit,
) {
    Row(
        Modifier.fillMaxWidth().padding(horizontal = 2.dp, vertical = 2.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        IconButton(onClick = onBack, enabled = !saving) {
            Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "返回编辑", tint = Ink)
        }
        Text(
            if (isSingleOccurrence) "更多设置 · 本次" else "更多设置",
            modifier = Modifier.weight(1f),
            color = Ink,
            style = MaterialTheme.typography.titleMedium,
            fontWeight = FontWeight.SemiBold,
        )
        TextButton(onClick = onSave, enabled = !saving) { Text("保存") }
    }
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
    Surface(
        modifier = modifier.height(48.dp).clip(RoundedCornerShape(12.dp)).clickable(onClick = onClick),
        color = if (selected) BlueSoft.copy(alpha = 0.7f) else MaterialTheme.colorScheme.surfaceVariant,
        shape = RoundedCornerShape(12.dp),
    ) {
        Row(
            Modifier.fillMaxSize().padding(horizontal = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            Icon(
                icon,
                contentDescription = null,
                tint = if (muted) Muted else if (selected) Blue else MutedStrong,
                modifier = Modifier.size(17.dp),
            )
            Text(
                label,
                color = if (muted) Muted else if (selected) BluePressed else MutedStrong,
                style = MaterialTheme.typography.labelLarge,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

@Composable
private fun ChecklistItemEditorRow(
    item: TaskChecklistItem,
    autoFocus: Boolean,
    onFocused: () -> Unit,
    onChange: (String) -> Unit,
    onToggle: (Boolean) -> Unit,
    onRemove: () -> Unit,
) {
    val focusRequester = remember { FocusRequester() }
    LaunchedEffect(autoFocus) {
        if (autoFocus) {
            focusRequester.requestFocus()
            onFocused()
        }
    }
    Row(
        Modifier.fillMaxWidth().heightIn(min = 42.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Checkbox(checked = item.completed, onCheckedChange = onToggle, modifier = Modifier.size(42.dp))
        BasicTextField(
            value = item.title,
            onValueChange = onChange,
            modifier = Modifier.weight(1f).focusRequester(focusRequester),
            textStyle = MaterialTheme.typography.bodyMedium.copy(
                color = if (item.completed) Muted else Ink,
                textDecoration = if (item.completed) TextDecoration.LineThrough else TextDecoration.None,
            ),
            cursorBrush = SolidColor(Blue),
            singleLine = true,
            decorationBox = { innerTextField ->
                Box(Modifier.fillMaxWidth().padding(vertical = 8.dp)) {
                    if (item.title.isBlank()) Text("待办事项", color = Muted, style = MaterialTheme.typography.bodyMedium)
                    innerTextField()
                }
            },
        )
        IconButton(onClick = onRemove, modifier = Modifier.size(36.dp)) {
            Icon(Icons.Filled.Close, contentDescription = "删除待办事项", tint = Muted, modifier = Modifier.size(17.dp))
        }
    }
}

@Composable
private fun EditorToolbar(
    tagCount: Int,
    checklistCount: Int,
    onTagClick: () -> Unit,
    onChecklistClick: () -> Unit,
) {
    HorizontalDivider(color = Line)
    Row(
        Modifier.fillMaxWidth().height(58.dp).padding(horizontal = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceEvenly,
    ) {
        ToolbarAction(
            icon = Icons.Filled.Sell,
            label = if (tagCount > 0) "标签 $tagCount" else "标签",
            onClick = onTagClick,
        )
        ToolbarAction(
            icon = Icons.Filled.Checklist,
            label = if (checklistCount > 0) "待办 $checklistCount" else "待办",
            onClick = onChecklistClick,
        )
    }
}

@Composable
private fun ToolbarAction(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    label: String,
    enabled: Boolean = true,
    onClick: () -> Unit,
) {
    Column(
        modifier = Modifier.width(98.dp).clip(RoundedCornerShape(12.dp))
            .clickable(enabled = enabled, onClick = onClick).padding(vertical = 6.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Icon(icon, contentDescription = label, tint = if (enabled) Ink else Muted.copy(alpha = 0.45f))
        Text(
            label,
            color = if (enabled) MutedStrong else Muted.copy(alpha = 0.45f),
            style = MaterialTheme.typography.labelSmall,
            maxLines = 1,
        )
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun AdvancedEditorContent(
    modifier: Modifier,
    initialTask: Task?,
    isSingleOccurrence: Boolean,
    categoryChoices: List<TaskCategory>,
    selectedCategoryLabel: String,
    parentLabel: String,
    parentChoices: List<Task>,
    parentMenuExpanded: Boolean,
    categoryMenuExpanded: Boolean,
    kanbanMenuExpanded: Boolean,
    kanbanStatus: String,
    kanbanStatuses: List<TaskKanbanStatus>,
    projectId: String,
    endDate: String,
    endTime: String,
    validDateRange: Boolean,
    reminderTimesJson: String,
    onCategoryMenuChange: (Boolean) -> Unit,
    onSelectCategory: (String) -> Unit,
    onParentMenuChange: (Boolean) -> Unit,
    onSelectParent: (String) -> Unit,
    onKanbanMenuChange: (Boolean) -> Unit,
    onSelectKanban: (String) -> Unit,
    onPickEndDate: () -> Unit,
    onPickEndTime: () -> Unit,
    onClearEnd: () -> Unit,
    onRemoveReminder: (Int) -> Unit,
    onAddReminder: () -> Unit,
    url: String,
    onUrlChange: (String) -> Unit,
    onDelete: () -> Unit,
) {
    val extraReminderTimes = reminderTimeLabels(reminderTimesJson)
    Column(
        modifier.fillMaxWidth().verticalScroll(rememberScrollState())
            .padding(horizontal = 18.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        EditorSelectRow(
            label = "分类",
            value = selectedCategoryLabel,
            onClick = { onCategoryMenuChange(true) },
            menuExpanded = categoryMenuExpanded,
            onDismiss = { onCategoryMenuChange(false) },
        ) {
            categoryChoices.forEach { item ->
                DropdownMenuItem(
                    text = { Text(item.name) },
                    onClick = { onSelectCategory(item.id) },
                )
            }
        }
        if (!isSingleOccurrence) {
            EditorSelectRow(
                label = "上级任务",
                value = parentLabel,
                onClick = { onParentMenuChange(true) },
                menuExpanded = parentMenuExpanded,
                onDismiss = { onParentMenuChange(false) },
            ) {
                DropdownMenuItem(
                    text = { Text("无上级任务") },
                    onClick = { onSelectParent("") },
                )
                parentChoices.forEach { candidate ->
                    DropdownMenuItem(
                        text = { Text(candidate.title, maxLines = 1, overflow = TextOverflow.Ellipsis) },
                        onClick = { onSelectParent(candidate.id) },
                    )
                }
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            QuickAddActionChip(
                label = if (endDate.isBlank()) "结束日期" else "至 $endDate",
                selected = endDate.isNotBlank(),
                icon = Icons.Filled.CalendarMonth,
                onClick = onPickEndDate,
            )
            QuickAddActionChip(
                label = if (endTime.isBlank()) "结束时间" else endTime,
                selected = endTime.isNotBlank(),
                icon = Icons.Filled.Notifications,
                onClick = onPickEndTime,
            )
            if (endDate.isNotBlank() || endTime.isNotBlank()) {
                TextButton(onClick = onClearEnd) { Text("清除") }
            }
        }
        if (!validDateRange) {
            Text("结束日期不能早于开始日期。", color = HighRed, fontSize = 11.sp)
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("提醒", color = MutedStrong, style = MaterialTheme.typography.bodyMedium)
            Spacer(Modifier.weight(1f))
            TextButton(onClick = onAddReminder) { Text("添加") }
        }
        if (extraReminderTimes.isNotEmpty()) {
            FlowRow(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                extraReminderTimes.forEachIndexed { index, value ->
                    TextButton(onClick = { onRemoveReminder(index) }) {
                        Text("$value ×", color = Blue, fontSize = 12.sp)
                    }
                }
            }
        }
        EditorSelectRow(
            label = "看板",
            value = kanbanStatusLabel(kanbanStatus, kanbanStatuses, projectId),
            onClick = { onKanbanMenuChange(true) },
            menuExpanded = kanbanMenuExpanded,
            onDismiss = { onKanbanMenuChange(false) },
        ) {
            kanbanStatusChoices(kanbanStatus, kanbanStatuses, projectId).forEach { (value, label) ->
                DropdownMenuItem(
                    text = { Text(label) },
                    onClick = { onSelectKanban(value) },
                )
            }
        }
        OutlinedTextField(
            value = url,
            onValueChange = onUrlChange,
            label = { Text("网页链接") },
            placeholder = { Text("https://example.com") },
            singleLine = true,
            shape = RoundedCornerShape(14.dp),
            modifier = Modifier.fillMaxWidth(),
        )
        if (initialTask != null) {
            TextButton(onClick = onDelete) {
                Text(if (isSingleOccurrence) "跳过本次" else "删除任务", color = HighRed)
            }
        }
    }
}

@Composable
private fun EditorSelectRow(
    label: String,
    value: String,
    onClick: () -> Unit,
    menuExpanded: Boolean,
    onDismiss: () -> Unit,
    content: @Composable () -> Unit,
) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(label, color = MutedStrong, style = MaterialTheme.typography.bodyMedium)
        Spacer(Modifier.width(12.dp))
        Box {
            TextButton(onClick = onClick) {
                Text(value, color = Blue, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            DropdownMenu(expanded = menuExpanded, onDismissRequest = onDismiss) { content() }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun TagPickerDialog(
    project: TaskProject?,
    selectedIds: List<String>,
    onDismiss: () -> Unit,
    onToggle: (String) -> Unit,
    onCreate: (String) -> Unit,
) {
    var input by remember { mutableStateOf("") }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("标签") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                val tags = project?.tags.orEmpty()
                if (tags.isEmpty()) {
                    Text("当前清单还没有标签，可以在下面新建。", color = Muted, style = MaterialTheme.typography.bodySmall)
                } else {
                    FlowRow(
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                        verticalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        tags.forEach { tag ->
                            FilterChip(
                                selected = tag.id in selectedIds,
                                onClick = { onToggle(tag.id) },
                                label = { Text("#${tag.name}") },
                            )
                        }
                    }
                }
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    OutlinedTextField(
                        value = input,
                        onValueChange = { input = it.take(40) },
                        label = { Text("新建标签") },
                        singleLine = true,
                        shape = RoundedCornerShape(14.dp),
                        modifier = Modifier.weight(1f),
                    )
                    IconButton(
                        onClick = {
                            val name = input.trim()
                            if (name.isNotBlank()) {
                                onCreate(name)
                                input = ""
                            }
                        },
                        enabled = input.isNotBlank(),
                    ) {
                        Icon(Icons.Filled.Add, contentDescription = "新建标签", tint = Blue)
                    }
                }
            }
        },
        confirmButton = { TextButton(onClick = onDismiss) { Text("完成") } },
    )
}
