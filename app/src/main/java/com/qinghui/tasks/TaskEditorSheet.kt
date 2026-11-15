package com.qinghui.tasks

import android.app.DatePickerDialog
import android.app.TimePickerDialog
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
import androidx.compose.material.icons.filled.AttachFile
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
import androidx.compose.material.icons.filled.Sell
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Checkbox
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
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
import androidx.compose.ui.platform.LocalContext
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
import org.json.JSONArray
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
    val context = LocalContext.current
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
    var repeatIntervalText by rememberSaveable(initialTask?.id) {
        mutableStateOf(
            runCatching { JSONObject(initialTask?.repeatJson.orEmpty()).optInt("interval", 1) }
                .getOrDefault(1)
                .toString(),
        )
    }
    var repeatEndCountText by rememberSaveable(initialTask?.id) {
        mutableStateOf(
            runCatching { JSONObject(initialTask?.repeatJson.orEmpty()).optInt("endCount", 1) }
                .getOrDefault(1)
                .toString(),
        )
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
    var showTagPicker by remember { mutableStateOf(false) }
    var categoryMenuExpanded by remember { mutableStateOf(false) }
    var parentMenuExpanded by remember { mutableStateOf(false) }
    var kanbanMenuExpanded by remember { mutableStateOf(false) }
    var repeatMenuExpanded by remember { mutableStateOf(false) }
    var repeatEndMenuExpanded by remember { mutableStateOf(false) }
    var pendingChecklistFocusId by remember { mutableStateOf<String?>(null) }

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
    val currentRepeatLabel = repeatRuleLabel(repeatJson)
    val repeatConfig = remember(repeatJson) {
        runCatching { JSONObject(repeatJson) }.getOrElse { JSONObject() }
    }
    val repeatEnabled = repeatConfig.optBoolean("enabled", false)
    val repeatType = repeatConfig.optString("type", "")
    val repeatEndType = repeatConfig.optString("endType", "never")
    val repeatEndDate = repeatConfig.optString("endDate", "")
    val repeatEndCount = repeatConfig.optInt("endCount", 0)
    val selectedWeekDays = remember(repeatJson, date) {
        repeatConfig.optJSONArray("weekDays")?.let { array -> (0 until array.length()).map { array.optInt(it) } }
            .orEmpty()
            .ifEmpty {
                if (repeatType == "weekly") {
                    val baseDate = runCatching { LocalDate.parse(date) }.getOrElse { LocalDate.now() }
                    listOf(baseDate.dayOfWeek.value % 7)
                } else emptyList()
            }
    }
    val validRepeatConfig = !repeatEnabled ||
        (repeatIntervalText.toIntOrNull()?.let { it in 1..99 } == true) && when (repeatEndType) {
            "date" -> runCatching {
                LocalDate.parse(repeatEndDate) >= runCatching { LocalDate.parse(date) }.getOrElse { LocalDate.now() }
            }.getOrDefault(false)
            "count" -> repeatEndCountText.toIntOrNull()?.let { it in 1..9999 } == true
            else -> true
        }
    val validRepeatEnd = if (isSingleOccurrence) date.isNotBlank() else validRepeatConfig
    val validDateRange = date.isBlank() || endDate.isBlank() ||
        runCatching { LocalDate.parse(endDate) >= LocalDate.parse(date) }.getOrDefault(false)
    val editorDateLabel = editorDateLabel(date)
    val timeLabel = if (time.isBlank()) "设时间" else time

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
        onDismissRequest = onDismiss,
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
                            onClose = onDismiss,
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
                            repeatEnabled = repeatEnabled,
                            repeatType = repeatType,
                            currentRepeatLabel = currentRepeatLabel,
                            repeatMenuExpanded = repeatMenuExpanded,
                            repeatEndMenuExpanded = repeatEndMenuExpanded,
                            repeatEndType = repeatEndType,
                            repeatEndDate = repeatEndDate,
                            repeatIntervalText = repeatIntervalText,
                            repeatEndCountText = repeatEndCountText,
                            selectedWeekDays = selectedWeekDays,
                            validRepeatEnd = validRepeatEnd,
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
                            onRepeatMenuChange = { repeatMenuExpanded = it },
                            onSelectRepeatType = { type ->
                                repeatJson = simpleRepeatConfig(type, date.ifBlank { defaultDueDate }, repeatJson)
                                repeatIntervalText = "1"
                                repeatMenuExpanded = false
                            },
                            onRepeatIntervalChange = { input ->
                                val digits = input.filter(Char::isDigit).take(2)
                                repeatIntervalText = digits
                                digits.toIntOrNull()?.takeIf { it > 0 }?.let { interval ->
                                    repeatJson = repeatConfig.put("interval", interval.coerceAtMost(99)).toString()
                                }
                            },
                            onToggleWeekDay = { day ->
                                val days = selectedWeekDays.toMutableSet()
                                if (day in days) {
                                    if (days.size > 1) days.remove(day)
                                } else days.add(day)
                                val next = JSONArray().apply { days.sorted().forEach(::put) }
                                repeatJson = repeatConfig.put("weekDays", next).toString()
                            },
                            onRepeatEndMenuChange = { repeatEndMenuExpanded = it },
                            onSelectRepeatEnd = { value ->
                                val next = JSONObject(repeatConfig.toString()).put("endType", value)
                                when (value) {
                                    "date" -> {
                                        next.put("endDate", repeatEndDate.ifBlank { date.ifBlank { Task.today() } })
                                        next.remove("endCount")
                                    }
                                    "count" -> {
                                        repeatEndCountText = repeatEndCount.takeIf { it > 0 }?.toString() ?: "1"
                                        next.put("endCount", repeatEndCountText.toIntOrNull() ?: 1)
                                        next.remove("endDate")
                                    }
                                    else -> {
                                        next.remove("endDate")
                                        next.remove("endCount")
                                    }
                                }
                                repeatJson = next.toString()
                                repeatEndMenuExpanded = false
                            },
                            onRepeatEndCountChange = { input ->
                                val digits = input.filter(Char::isDigit).take(4)
                                repeatEndCountText = digits
                                digits.toIntOrNull()?.takeIf { it > 0 }?.let { count ->
                                    repeatJson = repeatConfig.put("endCount", count.coerceAtMost(9999)).toString()
                                }
                            },
                            onPickRepeatEndDate = {
                                val initialDate = runCatching { LocalDate.parse(repeatEndDate) }
                                    .getOrElse { LocalDate.now() }
                                DatePickerDialog(
                                    context,
                                    { _, year, month, day ->
                                        repeatJson = repeatConfig.put(
                                            "endDate",
                                            "%04d-%02d-%02d".format(year, month + 1, day),
                                        ).toString()
                                    },
                                    initialDate.year,
                                    initialDate.monthValue - 1,
                                    initialDate.dayOfMonth,
                                ).show()
                            },
                            onPickEndDate = {
                                val fallbackDate = endDate.ifBlank { date.ifBlank { defaultDueDate } }
                                val initial = runCatching { LocalDate.parse(fallbackDate) }.getOrElse { LocalDate.now() }
                                DatePickerDialog(
                                    context,
                                    { _, year, month, day ->
                                        endDate = "%04d-%02d-%02d".format(year, month + 1, day)
                                    },
                                    initial.year,
                                    initial.monthValue - 1,
                                    initial.dayOfMonth,
                                ).show()
                            },
                            onPickEndTime = {
                                val pieces = endTime.split(":")
                                val hour = pieces.getOrNull(0)?.toIntOrNull() ?: 17
                                val minute = pieces.getOrNull(1)?.toIntOrNull() ?: 0
                                TimePickerDialog(
                                    context,
                                    { _, h, m -> endTime = "%02d:%02d".format(h, m) },
                                    hour,
                                    minute,
                                    true,
                                ).show()
                            },
                            onClearEnd = { endDate = ""; endTime = "" },
                            onRemoveReminder = { index ->
                                reminderTimesJson = removeReminderTimeAt(reminderTimesJson, index)
                            },
                            onAddReminder = {
                                val pieces = time.split(":")
                                val hour = pieces.getOrNull(0)?.toIntOrNull() ?: 9
                                val minute = pieces.getOrNull(1)?.toIntOrNull() ?: 0
                                TimePickerDialog(
                                    context,
                                    { _, h, m ->
                                        reminderTimesJson = appendReminderTime(
                                            reminderTimesJson,
                                            "%02d:%02d".format(h, m),
                                        )
                                    },
                                    hour,
                                    minute,
                                    true,
                                ).show()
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
                                    val initial = runCatching { LocalDate.parse(date) }
                                        .getOrElse { runCatching { LocalDate.parse(defaultDueDate) }.getOrElse { LocalDate.now() } }
                                    DatePickerDialog(
                                        context,
                                        { _, year, month, day ->
                                            date = "%04d-%02d-%02d".format(year, month + 1, day)
                                        },
                                        initial.year,
                                        initial.monthValue - 1,
                                        initial.dayOfMonth,
                                    ).show()
                                },
                                onPickTime = {
                                    if (date.isBlank()) date = Task.today()
                                    val pieces = time.split(":")
                                    val hour = pieces.getOrNull(0)?.toIntOrNull() ?: 9
                                    val minute = pieces.getOrNull(1)?.toIntOrNull() ?: 0
                                    TimePickerDialog(
                                        context,
                                        { _, h, m -> time = "%02d:%02d".format(h, m) },
                                        hour,
                                        minute,
                                        true,
                                    ).show()
                                },
                            )
                            BasicTextField(
                                value = title,
                                onValueChange = { title = it.take(200) },
                                modifier = Modifier.fillMaxWidth().padding(vertical = 6.dp)
                                    .focusRequester(titleFocusRequester),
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
    if (showDeleteConfirmation && initialTask != null) {
        AlertDialog(
            onDismissRequest = { showDeleteConfirmation = false },
            title = { Text(if (isSingleOccurrence) "跳过本次？" else "删除任务？") },
            text = {
                Text(
                    if (isSingleOccurrence) "这只会跳过当前日期的一次重复任务，其他日期不受影响。"
                    else "删除后会从本机列表移除；已同步的任务会在下次同步时从云端清单移除。",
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
        modifier = modifier.height(44.dp).clip(RoundedCornerShape(12.dp)).clickable(onClick = onClick),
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
        ToolbarAction(
            icon = Icons.Filled.AttachFile,
            label = "附件",
            enabled = false,
            onClick = {},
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
    repeatEnabled: Boolean,
    repeatType: String,
    currentRepeatLabel: String,
    repeatMenuExpanded: Boolean,
    repeatEndMenuExpanded: Boolean,
    repeatEndType: String,
    repeatEndDate: String,
    repeatIntervalText: String,
    repeatEndCountText: String,
    selectedWeekDays: List<Int>,
    validRepeatEnd: Boolean,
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
    onRepeatMenuChange: (Boolean) -> Unit,
    onSelectRepeatType: (String) -> Unit,
    onRepeatIntervalChange: (String) -> Unit,
    onToggleWeekDay: (Int) -> Unit,
    onRepeatEndMenuChange: (Boolean) -> Unit,
    onSelectRepeatEnd: (String) -> Unit,
    onRepeatEndCountChange: (String) -> Unit,
    onPickRepeatEndDate: () -> Unit,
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
        if (!isSingleOccurrence) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("重复", color = MutedStrong, style = MaterialTheme.typography.bodyMedium)
                Spacer(Modifier.width(12.dp))
                Box {
                    TextButton(onClick = { onRepeatMenuChange(true) }) {
                        Text(currentRepeatLabel, color = Blue)
                    }
                    DropdownMenu(
                        expanded = repeatMenuExpanded,
                        onDismissRequest = { onRepeatMenuChange(false) },
                    ) {
                        listOf(
                            "" to "不重复",
                            "daily" to "每天",
                            "weekly" to "每周",
                            "monthly" to "每月",
                            "yearly" to "每年",
                        ).forEach { (type, label) ->
                            DropdownMenuItem(
                                text = { Text(label) },
                                onClick = { onSelectRepeatType(type) },
                            )
                        }
                    }
                }
            }
            if (repeatEnabled) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("间隔", color = MutedStrong, style = MaterialTheme.typography.bodyMedium)
                    OutlinedTextField(
                        value = repeatIntervalText,
                        onValueChange = onRepeatIntervalChange,
                        modifier = Modifier.width(76.dp),
                        singleLine = true,
                        shape = RoundedCornerShape(12.dp),
                    )
                    Text(
                        when (repeatType) {
                            "daily" -> "天"
                            "weekly" -> "周"
                            "monthly" -> "月"
                            "yearly" -> "年"
                            else -> "次"
                        },
                        color = MutedStrong,
                    )
                }
                if (repeatType == "weekly") {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("星期", color = MutedStrong, style = MaterialTheme.typography.bodyMedium)
                        Spacer(Modifier.width(6.dp))
                        listOf("日", "一", "二", "三", "四", "五", "六").forEachIndexed { day, label ->
                            TextButton(onClick = { onToggleWeekDay(day) }, modifier = Modifier.weight(1f)) {
                                Text(
                                    label,
                                    color = if (day in selectedWeekDays) Blue else Muted,
                                    fontWeight = if (day in selectedWeekDays) FontWeight.Bold else FontWeight.Normal,
                                )
                            }
                        }
                    }
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("结束", color = MutedStrong, style = MaterialTheme.typography.bodyMedium)
                    Spacer(Modifier.width(8.dp))
                    Box {
                        TextButton(onClick = { onRepeatEndMenuChange(true) }) {
                            Text(
                                when (repeatEndType) {
                                    "date" -> "指定日期"
                                    "count" -> "重复次数"
                                    else -> "永不结束"
                                },
                                color = Blue,
                            )
                        }
                        DropdownMenu(
                            expanded = repeatEndMenuExpanded,
                            onDismissRequest = { onRepeatEndMenuChange(false) },
                        ) {
                            listOf("never" to "永不结束", "date" to "指定日期", "count" to "重复次数")
                                .forEach { (value, label) ->
                                    DropdownMenuItem(
                                        text = { Text(label) },
                                        onClick = { onSelectRepeatEnd(value) },
                                    )
                                }
                        }
                    }
                    when (repeatEndType) {
                        "date" -> TextButton(onClick = onPickRepeatEndDate) {
                            Text(repeatEndDate.ifBlank { "选择日期" }, color = if (validRepeatEnd) Blue else HighRed)
                        }
                        "count" -> {
                            OutlinedTextField(
                                value = repeatEndCountText,
                                onValueChange = onRepeatEndCountChange,
                                modifier = Modifier.width(76.dp),
                                singleLine = true,
                                shape = RoundedCornerShape(12.dp),
                            )
                            Text("次", color = MutedStrong)
                        }
                    }
                }
                if (!validRepeatEnd) {
                    Text("请检查重复间隔和结束条件。", color = HighRed, fontSize = 11.sp)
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
