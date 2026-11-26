package com.qinghui.tasks

import com.qinghui.tasks.appearance.qhQuickUsesWideAction
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhStyle
import android.view.WindowManager
import androidx.core.view.WindowCompat
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import com.qinghui.tasks.design.QhIcons as Icons
import com.qinghui.tasks.design.QhIcon as Icon
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.PlainTooltip
import androidx.compose.material3.TooltipBox
import androidx.compose.material3.TooltipDefaults
import androidx.compose.material3.rememberTooltipState
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import com.qinghui.tasks.design.QhAlertDialog as AlertDialog
import com.qinghui.tasks.design.QhButton as Button
import com.qinghui.tasks.design.QhDropdownMenu as DropdownMenu
import com.qinghui.tasks.design.QhDropdownMenuItem as DropdownMenuItem
import com.qinghui.tasks.design.QhOutlinedTextField as OutlinedTextField
import com.qinghui.tasks.design.QhTextButton as TextButton
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.design.qhReadableContentColor
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.DialogWindowProvider
import com.qinghui.tasks.design.QhMotion
import com.qinghui.tasks.data.*
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale

internal data class QuickAddDraft(
    val title: String,
    val note: String,
    val dueDate: String,
    val dueTime: String,
    val endDate: String,
    val endTime: String,
    val checklistItemsJson: String,
    val reminderTime: String,
    val repeatJson: String,
    val projectId: String,
    val categoryId: String,
    val priority: TaskPriority,
    val tagIdsJson: String,
)

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun QuickAddDialog(
    title: String,
    saving: Boolean,
    defaultDate: String,
    projects: List<TaskProject>,
    categories: List<TaskCategory>,
    defaultProjectId: String,
    defaultCategoryId: String,
    defaultTagIdsJson: String,
    onTitleChange: (String) -> Unit,
    onDismiss: () -> Unit,
    onProjectTagsChanged: (String, List<ProjectTag>) -> Unit,
    onQuickAdd: (QuickAddDraft) -> Unit,
    onMore: (QuickAddDraft) -> Unit,
) {
    val largeFont = LocalDensity.current.fontScale >= 1.5f
    var note by rememberSaveable { mutableStateOf("") }
    var checklistItems by remember { mutableStateOf(emptyList<TaskChecklistItem>()) }
    var selectedDate by rememberSaveable(defaultDate) { mutableStateOf(defaultDate) }
    var selectedDueTime by rememberSaveable(defaultDate) { mutableStateOf("") }
    var selectedEndTime by rememberSaveable(defaultDate) { mutableStateOf("") }
    var selectedAllDay by rememberSaveable(defaultDate) { mutableStateOf(false) }
    var selectedReminderTime by rememberSaveable(defaultDate) { mutableStateOf("") }
    var repeatJson by rememberSaveable(defaultDate) { mutableStateOf("") }
    var projectId by rememberSaveable(defaultProjectId) { mutableStateOf(defaultProjectId) }
    var categoryId by rememberSaveable(defaultCategoryId) { mutableStateOf(defaultCategoryId) }
    var priority by rememberSaveable(defaultProjectId) { mutableStateOf(TaskPriority.NONE) }
    var tagIdsJson by rememberSaveable(defaultProjectId, defaultTagIdsJson) { mutableStateOf(defaultTagIdsJson) }
    var suppressParsedDate by rememberSaveable { mutableStateOf(false) }
    var suppressParsedReminder by rememberSaveable { mutableStateOf(false) }
    var suppressParsedPriority by rememberSaveable { mutableStateOf(false) }
    var suppressParsedProject by rememberSaveable { mutableStateOf(false) }
    var suppressParsedTags by rememberSaveable { mutableStateOf(false) }
    var showDateTimeSheet by remember { mutableStateOf(false) }
    var projectMenuExpanded by remember { mutableStateOf(false) }
    var priorityMenuExpanded by remember { mutableStateOf(false) }
    var tagMenuExpanded by remember { mutableStateOf(false) }
    var moreMenuExpanded by remember { mutableStateOf(false) }
    var showChecklistEditor by remember { mutableStateOf(false) }
    var showNewTagDialog by remember { mutableStateOf(false) }
    var newTagName by rememberSaveable(defaultProjectId) { mutableStateOf("") }
    val sheetInteraction = remember { MutableInteractionSource() }
    val scrimInteraction = remember { MutableInteractionSource() }
    val titleFocusRequester = remember { FocusRequester() }
    val focusManager = LocalFocusManager.current
    val keyboardController = LocalSoftwareKeyboardController.current
    val sheetOffset = remember { Animatable(24f) }
    LaunchedEffect(Unit) {
        titleFocusRequester.requestFocus()
        sheetOffset.animateTo(0f, tween(QhMotion.Standard))
    }
    val parsedTitle = remember(title) { QuickAddTextParser.parse(title) }
    val manualProject = projects.firstOrNull { it.id == projectId } ?: TaskProject.defaultProjects.first()
    val parsedProject = parsedTitle.projectName
        .takeUnless { suppressParsedProject }
        ?.let { name ->
            projects.firstOrNull {
                projectDisplayName(it).equals(name, ignoreCase = true) ||
                    it.name.equals(name, ignoreCase = true)
            }
        }
    val selectedProject = parsedProject ?: manualProject
    val parsedPriority = parsedTitle.priority.takeUnless { suppressParsedPriority }
    val effectivePriority = parsedPriority ?: priority
    val parsedDueDate = parsedTitle.dueDate.takeUnless { suppressParsedDate }
    val parsedReminderTime = parsedTitle.reminderTime.takeUnless { suppressParsedReminder }
    val effectiveDueDate = parsedDueDate ?: selectedDate
    val effectiveReminderTime = parsedReminderTime ?: selectedReminderTime
    val manualTagIds = remember(tagIdsJson) { TaskTagIds.decode(tagIdsJson) }
    val availableTagIds = selectedProject.tags.mapTo(hashSetOf()) { it.id }
    val parsedTagNames = parsedTitle.tagNames.takeUnless { suppressParsedTags }.orEmpty()
    val parsedTags = parsedTagNames.mapNotNull { name ->
        selectedProject.tags.firstOrNull { it.name.equals(name, ignoreCase = true) }
    }
    val parsedTagIds = parsedTags.mapTo(hashSetOf()) { it.id }
    val tagIds = (manualTagIds.filter { it in availableTagIds } + parsedTagIds).distinct()
    val unresolvedTagNames = parsedTagNames.filter { name ->
        selectedProject.tags.none { it.name.equals(name, ignoreCase = true) }
    }
    val tagOptions = selectedProject.tags.sortedBy { it.name.lowercase(Locale.ROOT) }
    val selectedCategory = categories.firstOrNull { it.id == categoryId }
    fun buildDraft(createParsedTags: Boolean): QuickAddDraft {
        val existingTags = selectedProject.tags.toMutableList()
        val finalTagIds = tagIds.toMutableList()
        val newTags = mutableListOf<ProjectTag>()
        if (createParsedTags) {
            parsedTagNames.forEach { name ->
                val existing = existingTags.firstOrNull { it.name.equals(name, ignoreCase = true) }
                val tag = existing ?: ProjectTag(name = name).also {
                    existingTags += it
                    newTags += it
                }
                if (tag.id !in finalTagIds) finalTagIds += tag.id
            }
            if (newTags.isNotEmpty()) {
                onProjectTagsChanged(selectedProject.id, existingTags)
            }
        }
        return QuickAddDraft(
            title = parsedTitle.title,
            note = note.trim(),
            dueDate = effectiveDueDate.ifBlank {
                if (effectiveReminderTime.isNotBlank()) Task.today() else ""
            },
            dueTime = selectedDueTime,
            endDate = if (
                effectiveDueDate.isNotBlank() &&
                (selectedAllDay || selectedEndTime.isNotBlank())
            ) {
                effectiveDueDate
            } else {
                ""
            },
            endTime = if (selectedAllDay) "" else selectedEndTime,
            checklistItemsJson = TaskChecklistItems.encode(
                checklistItems.filter { it.title.isNotBlank() },
            ),
            reminderTime = effectiveReminderTime,
            repeatJson = repeatJson,
            projectId = selectedProject.id,
            categoryId = categoryId,
            priority = effectivePriority,
            tagIdsJson = TaskTagIds.encode(finalTagIds),
        )
    }

    val wideAction = qhQuickUsesWideAction()
    val sheetStyle = qhStyle(QhRole.Sheet)
    val inputStyle = qhStyle(QhRole.Input)
    val corner = sheetStyle.corner(28.dp)
    val addTask: @Composable (Modifier) -> Unit = { modifier ->
        Button(
            enabled = parsedTitle.title.isNotBlank() && !saving,
            onClick = { onQuickAdd(buildDraft(createParsedTags = true)) },
            modifier = modifier.testTag("quick-add-submit"),
        ) { Text(if (saving) "添加中…" else "添加任务") }
    }
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(
            usePlatformDefaultWidth = false,
            decorFitsSystemWindows = false,
        ),
    ) {
        val dialogView = LocalView.current
        SideEffect {
            val window = (dialogView.parent as? DialogWindowProvider)?.window ?: return@SideEffect
            window.setWindowAnimations(0)
            window.setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE)
            // The modal scrim darkens the status bar in both app themes.
            WindowCompat.getInsetsController(window, dialogView).isAppearanceLightStatusBars = false
        }
        Box(
            Modifier.fillMaxSize().background(Color(0x55000000)).clickable(
                interactionSource = scrimInteraction,
                indication = null,
                onClick = onDismiss,
            ).statusBarsPadding().imePadding().navigationBarsPadding()
                .testTag("quick-add-viewport"),
            contentAlignment = Alignment.BottomCenter,
        ) {
            Surface(
                modifier = Modifier.fillMaxWidth().heightIn(max = if (largeFont) 740.dp else 560.dp)
                    .testTag("quick-add-sheet")
                    .graphicsLayer { translationY = sheetOffset.value.dp.toPx() }
                    .clickable(interactionSource = sheetInteraction, indication = null, onClick = {}),
                shape = RoundedCornerShape(topStart = corner, topEnd = corner),
                color = Surface,
                shadowElevation = 2.dp,
            ) {
                Column(
                    Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp, vertical = 10.dp),
                    verticalArrangement = Arrangement.spacedBy(sheetStyle.space(8.dp)),
                ) {
                    Box(
                        Modifier.align(Alignment.CenterHorizontally).width(38.dp).height(4.dp)
                            .clip(RoundedCornerShape(2.dp)).background(Line),
                    )
                    BasicTextField(
                        value = title,
                        onValueChange = { onTitleChange(it.take(200)) },
                        textStyle = TextStyle(
                            color = Ink,
                            fontFamily = MaterialTheme.typography.titleMedium.fontFamily,
                            fontWeight = FontWeight.SemiBold,
                            fontSize = 17.sp,
                            lineHeight = 23.sp,
                        ),
                        singleLine = !largeFont,
                        minLines = 1,
                        maxLines = if (largeFont) 4 else 1,
                        cursorBrush = SolidColor(inputStyle.accent?.emphasis ?: Blue),
                        modifier = Modifier.fillMaxWidth().padding(horizontal = 2.dp, vertical = 7.dp)
                            .testTag("quick-add-title")
                            .focusRequester(titleFocusRequester),
                        decorationBox = { innerTextField ->
                            Box(Modifier.fillMaxWidth()) {
                                if (title.isBlank()) Text("准备做什么？", color = Muted, style = MaterialTheme.typography.titleMedium)
                                innerTextField()
                            }
                        },
                    )
                    val recognition = buildList {
                        parsedDueDate?.let { add(todayDisplay(it)) }
                        parsedReminderTime?.let { add("$it 提醒") }
                        parsedPriority?.let { add("${it.label}优先级") }
                        parsedTitle.projectName?.takeUnless { suppressParsedProject }?.let { name ->
                            add(if (parsedProject == null) "@$name 未找到" else "@${parsedProject.name}")
                        }
                        parsedTagNames.forEach { name ->
                            add(if (name in unresolvedTagNames) "#$name 新标签" else "#$name")
                        }
                    }
                    if (recognition.isNotEmpty()) {
                        Text(
                            "识别为 ${recognition.joinToString(" · ")}",
                            modifier = Modifier.padding(start = 2.dp),
                            color = Blue,
                            style = MaterialTheme.typography.labelMedium,
                        )
                    }
                    BasicTextField(
                        value = note,
                        onValueChange = { note = it.take(1000) },
                        textStyle = MaterialTheme.typography.bodyMedium.copy(color = Ink),
                        cursorBrush = SolidColor(inputStyle.accent?.emphasis ?: Blue),
                        modifier = Modifier.fillMaxWidth().padding(horizontal = 2.dp, vertical = 5.dp)
                            .testTag("quick-add-description"),
                        minLines = 2,
                        maxLines = 3,
                        decorationBox = { innerTextField ->
                            Box(Modifier.fillMaxWidth().heightIn(min = 42.dp)) {
                                if (note.isBlank()) Text("描述", color = Muted, style = MaterialTheme.typography.bodyMedium)
                                innerTextField()
                            }
                        },
                    )
                    val scheduleValue = quickScheduleValue(
                        date = effectiveDueDate,
                        dueTime = selectedDueTime,
                        endTime = selectedEndTime,
                        allDay = selectedAllDay,
                    )
                    val selectedTags = tagOptions.filter { it.id in tagIds }
                    FlowRow(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(2.dp),
                        verticalArrangement = Arrangement.Center,
                    ) {
                        TaskToolButton(
                            icon = Icons.Filled.CalendarMonth,
                            value = scheduleValue,
                            contentDescription = if (scheduleValue.isBlank()) {
                                "设置日期和时间"
                            } else {
                                "日程：$scheduleValue"
                            },
                            active = scheduleValue.isNotBlank(),
                            modifier = Modifier.widthIn(max = 132.dp).testTag("quick-add-schedule"),
                        ) {
                            focusManager.clearFocus(force = true)
                            keyboardController?.hide()
                            showDateTimeSheet = true
                        }
                        Box {
                            TaskToolButton(
                                icon = Icons.Filled.Flag,
                                contentDescription = "优先级，${
                                    if (effectivePriority == TaskPriority.NONE) "未设置" else effectivePriority.label
                                }",
                                active = effectivePriority != TaskPriority.NONE,
                                tint = when (effectivePriority) {
                                    TaskPriority.HIGH -> HighRed
                                    TaskPriority.MEDIUM -> Amber
                                    TaskPriority.LOW -> Blue
                                    TaskPriority.NONE -> MutedStrong
                                },
                                modifier = Modifier.testTag("quick-add-priority"),
                                onClick = { priorityMenuExpanded = true },
                            )
                            DropdownMenu(expanded = priorityMenuExpanded, onDismissRequest = { priorityMenuExpanded = false }) {
                                TaskPriority.entries.forEach { option ->
                                    DropdownMenuItem(
                                        text = { Text(if (option == TaskPriority.NONE) "无优先级" else "${option.label}优先级") },
                                        onClick = {
                                            priority = option
                                            suppressParsedPriority = true
                                            priorityMenuExpanded = false
                                        },
                                    )
                                }
                            }
                        }
                        Box {
                            TaskToolButton(
                                icon = Icons.AutoMirrored.Filled.Label,
                                contentDescription = "标签，${
                                    selectedTags.joinToString("、") { it.name }.ifBlank { "未选择" }
                                }",
                                active = tagIds.isNotEmpty(),
                                modifier = Modifier.testTag("quick-add-tags"),
                                onClick = { tagMenuExpanded = true },
                            )
                            DropdownMenu(
                                expanded = tagMenuExpanded,
                                onDismissRequest = { tagMenuExpanded = false },
                                modifier = Modifier.heightIn(max = 360.dp),
                            ) {
                                tagOptions.forEach { tag ->
                                    DropdownMenuItem(
                                        text = { Text(if (tag.id in tagIds) "✓ #${tag.name}" else "#${tag.name}") },
                                        onClick = {
                                            suppressParsedTags = true
                                            tagIdsJson = TaskTagIds.encode(
                                                if (tag.id in tagIds) tagIds - tag.id else tagIds + tag.id,
                                            )
                                        },
                                    )
                                }
                                DropdownMenuItem(
                                    text = { Text("＋ 新建标签") },
                                    onClick = { tagMenuExpanded = false; showNewTagDialog = true },
                                )
                            }
                        }
                        Box {
                            TaskToolButton(
                                icon = Icons.Filled.FolderOpen,
                                contentDescription = "清单，${projectDisplayName(selectedProject)}",
                                active = selectedProject.id != "inbox",
                                modifier = Modifier.testTag("quick-add-project"),
                                onClick = { projectMenuExpanded = true },
                            )
                            DropdownMenu(
                                expanded = projectMenuExpanded,
                                onDismissRequest = { projectMenuExpanded = false },
                                modifier = Modifier.heightIn(max = 360.dp),
                            ) {
                                projects.forEach { project ->
                                    DropdownMenuItem(
                                        text = { Text(projectDisplayName(project)) },
                                        onClick = {
                                            projectId = project.id
                                            val availableTagIds = project.tags.mapTo(mutableSetOf()) { it.id }
                                            tagIdsJson = TaskTagIds.encode(tagIds.filter { it in availableTagIds })
                                            suppressParsedProject = true
                                            projectMenuExpanded = false
                                        },
                                    )
                                }
                            }
                        }
                        TaskToolButton(
                            icon = Icons.Filled.Checklist,
                            value = checklistItems.size.takeIf { it > 0 }?.toString().orEmpty(),
                            contentDescription = if (checklistItems.isEmpty()) {
                                "添加待办"
                            } else {
                                "待办，${checklistItems.size}项"
                            },
                            active = checklistItems.isNotEmpty(),
                            modifier = Modifier.testTag("quick-add-checklist"),
                            onClick = { showChecklistEditor = true },
                        )
                        Box {
                            TaskToolButton(
                                icon = Icons.Filled.MoreVert,
                                contentDescription = "更多属性",
                                modifier = Modifier.testTag("quick-add-more"),
                                onClick = { moreMenuExpanded = true },
                            )
                            DropdownMenu(
                                expanded = moreMenuExpanded,
                                onDismissRequest = { moreMenuExpanded = false },
                                modifier = Modifier.heightIn(max = 420.dp),
                            ) {
                                categories.forEach { category ->
                                    DropdownMenuItem(
                                        text = {
                                            Text(
                                                (if (category.id == categoryId) "✓ " else "") +
                                                    "分类：${category.name}",
                                            )
                                        },
                                        onClick = {
                                            categoryId = category.id
                                            moreMenuExpanded = false
                                        },
                                    )
                                }
                                DropdownMenuItem(
                                    text = { Text("详细设置") },
                                    onClick = {
                                        moreMenuExpanded = false
                                        onMore(buildDraft(createParsedTags = true))
                                    },
                                )
                            }
                        }
                    }
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                        addTask(if (wideAction) Modifier.fillMaxWidth() else Modifier)
                    }
                }
            }
        }
    }
    if (showDateTimeSheet) {
        QuickDateTimeSheet(
            initialDate = effectiveDueDate.ifBlank { Task.today() },
            initialDueTime = selectedDueTime,
            initialEndDate = effectiveDueDate,
            initialEndTime = selectedEndTime,
            initialReminderTime = effectiveReminderTime,
            initialRepeatJson = repeatJson,
            initialAllDay = selectedAllDay,
            initialTab = if (selectedAllDay || selectedEndTime.isNotBlank()) {
                QuickDateTimeTab.Range
            } else {
                QuickDateTimeTab.Date
            },
            onDismiss = { showDateTimeSheet = false },
            onApply = { value ->
                selectedDate = value.date
                selectedDueTime = value.dueTime
                selectedEndTime = value.endTime
                selectedReminderTime = value.reminderTime
                repeatJson = value.repeatJson
                selectedAllDay = value.allDay
                suppressParsedDate = true
                suppressParsedReminder = true
                showDateTimeSheet = false
            },
            onClear = {
                selectedDate = ""
                selectedDueTime = ""
                selectedEndTime = ""
                selectedReminderTime = ""
                repeatJson = ""
                selectedAllDay = false
                suppressParsedDate = true
                suppressParsedReminder = true
                showDateTimeSheet = false
            },
        )
    }
    if (showChecklistEditor) {
        QuickChecklistSheet(
            initialItems = checklistItems,
            onDismiss = { showChecklistEditor = false },
            onApply = {
                checklistItems = it
                showChecklistEditor = false
            },
        )
    }
    if (showNewTagDialog) {
        AlertDialog(
            onDismissRequest = { showNewTagDialog = false; newTagName = "" },
            title = { Text("新建标签") },
            text = {
                OutlinedTextField(
                    value = newTagName,
                    onValueChange = { newTagName = it.take(40) },
                    label = { Text("标签名称") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
            },
            confirmButton = {
                TextButton(
                    enabled = newTagName.isNotBlank(),
                    onClick = {
                        suppressParsedTags = true
                        val projectTags = selectedProject.tags
                        val name = newTagName.trim()
                        val tag = projectTags.firstOrNull { it.name.equals(name, ignoreCase = true) }
                            ?: ProjectTag(name = name).also {
                                onProjectTagsChanged(selectedProject.id, projectTags + it)
                            }
                        tagIdsJson = TaskTagIds.encode((tagIds + tag.id).distinct())
                        newTagName = ""
                        showNewTagDialog = false
                    },
                ) { Text("创建并选中") }
            },
            dismissButton = { TextButton(onClick = { showNewTagDialog = false; newTagName = "" }) { Text("取消") } },
        )
    }
}

@Composable
internal fun QuickAddActionChip(label: String, selected: Boolean, icon: ImageVector? = null, onClick: () -> Unit) {
    val control = qhStyle(QhRole.Chip)
    val shape = control.shape(20.dp)
    val background = if (selected) control.accent?.soft ?: BlueSoft else ControlSurface
    val foreground = qhReadableContentColor(if (selected) control.accent?.emphasis ?: BluePressed else MutedStrong, background)
    val interactionSource = remember { MutableInteractionSource() }
    val haptic = LocalHapticFeedback.current
    Surface(
        modifier = Modifier
            .heightIn(min = 48.dp)
            .clip(shape)
            .pressScale(interactionSource, pressedScale = 0.96f)
            .clickable(
                interactionSource = interactionSource,
                indication = null,
            ) {
                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                onClick()
            },
        color = background,
        shape = shape,
    ) {
        Row(
            modifier = Modifier.padding(horizontal = control.space(12.dp), vertical = 8.dp),
            horizontalArrangement = Arrangement.spacedBy(5.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (icon != null) Icon(icon, contentDescription = null, tint = foreground, modifier = Modifier.size(16.dp))
            Text(label, color = foreground, style = MaterialTheme.typography.labelLarge, maxLines = 1)
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun TaskToolButton(
    icon: ImageVector,
    contentDescription: String,
    modifier: Modifier = Modifier,
    active: Boolean = false,
    tint: Color? = null,
    value: String = "",
    onClick: () -> Unit,
) {
    val style = qhStyle(QhRole.Icon)
    val interactionSource = remember { MutableInteractionSource() }
    TooltipBox(
        positionProvider = TooltipDefaults.rememberPlainTooltipPositionProvider(),
        tooltip = { PlainTooltip { Text(contentDescription) } },
        state = rememberTooltipState(),
    ) {
        Row(
            modifier = modifier
                .sizeIn(minWidth = 48.dp, minHeight = 48.dp)
                .clip(style.shape(14.dp))
                .pressScale(interactionSource, pressedScale = 0.94f)
                .clickable(
                    interactionSource = interactionSource,
                    indication = null,
                    role = androidx.compose.ui.semantics.Role.Button,
                    onClick = onClick,
                )
                .padding(horizontal = style.space(7.dp), vertical = 8.dp),
            horizontalArrangement = Arrangement.spacedBy(5.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(
                icon,
                contentDescription = contentDescription,
                tint = style.accent?.emphasis ?: tint ?: if (active) Blue else MutedStrong,
                modifier = Modifier.size(22.dp),
            )
            if (value.isNotBlank()) {
                Text(
                    value,
                    color = if (active) Blue else MutedStrong,
                    style = MaterialTheme.typography.labelLarge,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}

private fun quickScheduleValue(
    date: String,
    dueTime: String,
    endTime: String,
    allDay: Boolean,
): String {
    val parsed = runCatching { LocalDate.parse(date) }.getOrNull()
    if (parsed == null) return dueTime
    val today = LocalDate.now()
    val dateLabel = when (parsed) {
        today -> "今天"
        today.plusDays(1) -> "明天"
        else -> parsed.format(DateTimeFormatter.ofPattern("M月d日", Locale.CHINA))
    }
    return when {
        allDay -> "$dateLabel, 全天"
        dueTime.isBlank() -> dateLabel
        endTime.isNotBlank() -> "$dateLabel, $dueTime-$endTime"
        else -> "$dateLabel, $dueTime"
    }
}
