package com.qinghui.tasks

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Label
import androidx.compose.material.icons.filled.*
import com.qinghui.tasks.design.QhIcon as Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import com.qinghui.tasks.design.QhAlertDialog as AlertDialog
import com.qinghui.tasks.design.QhButton as Button
import com.qinghui.tasks.design.QhDropdownMenu as DropdownMenu
import com.qinghui.tasks.design.QhDropdownMenuItem as DropdownMenuItem
import com.qinghui.tasks.design.QhOutlinedTextField as OutlinedTextField
import com.qinghui.tasks.design.QhTextButton as TextButton
import com.qinghui.tasks.design.QhTimePickerDialog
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
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.qinghui.tasks.data.*
import java.util.Locale

internal data class QuickAddDraft(
    val title: String,
    val note: String,
    val dueDate: String,
    val reminderTime: String,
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
    var selectedDate by rememberSaveable(defaultDate) { mutableStateOf(defaultDate) }
    var selectedReminderTime by rememberSaveable(defaultDate) { mutableStateOf("") }
    var projectId by rememberSaveable(defaultProjectId) { mutableStateOf(defaultProjectId) }
    var categoryId by rememberSaveable(defaultCategoryId) { mutableStateOf(defaultCategoryId) }
    var priority by rememberSaveable(defaultProjectId) { mutableStateOf(TaskPriority.NONE) }
    var tagIdsJson by rememberSaveable(defaultProjectId, defaultTagIdsJson) { mutableStateOf(defaultTagIdsJson) }
    var suppressParsedDate by rememberSaveable { mutableStateOf(false) }
    var suppressParsedReminder by rememberSaveable { mutableStateOf(false) }
    var suppressParsedPriority by rememberSaveable { mutableStateOf(false) }
    var suppressParsedProject by rememberSaveable { mutableStateOf(false) }
    var suppressParsedTags by rememberSaveable { mutableStateOf(false) }
    var showDatePicker by remember { mutableStateOf(false) }
    var showReminderTimePicker by remember { mutableStateOf(false) }
    var projectMenuExpanded by remember { mutableStateOf(false) }
    var categoryMenuExpanded by remember { mutableStateOf(false) }
    var priorityMenuExpanded by remember { mutableStateOf(false) }
    var tagMenuExpanded by remember { mutableStateOf(false) }
    var showNewTagDialog by remember { mutableStateOf(false) }
    var newTagName by rememberSaveable(defaultProjectId) { mutableStateOf("") }
    val sheetInteraction = remember { MutableInteractionSource() }
    val scrimInteraction = remember { MutableInteractionSource() }
    val titleFocusRequester = remember { FocusRequester() }
    LaunchedEffect(Unit) { titleFocusRequester.requestFocus() }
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
            reminderTime = effectiveReminderTime,
            projectId = selectedProject.id,
            categoryId = categoryId,
            priority = effectivePriority,
            tagIdsJson = TaskTagIds.encode(finalTagIds),
        )
    }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(
            usePlatformDefaultWidth = false,
            decorFitsSystemWindows = false,
        ),
    ) {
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
                    .clickable(interactionSource = sheetInteraction, indication = null, onClick = {}),
                shape = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp),
                color = Surface,
                shadowElevation = 2.dp,
            ) {
                Column(
                    Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp, vertical = 10.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp),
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
                        cursorBrush = SolidColor(Blue),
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
                        cursorBrush = SolidColor(Blue),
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
                    FlowRow(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                        maxItemsInEachRow = 3,
                    ) {
                        QuickAddActionChip(
                            if (effectiveDueDate.isBlank()) "日期" else todayDisplay(effectiveDueDate),
                            effectiveDueDate.isNotBlank(),
                            Icons.Filled.CalendarMonth,
                        ) { showDatePicker = true }
                        Box {
                            QuickAddActionChip(
                                if (effectivePriority == TaskPriority.NONE) "优先级" else "${effectivePriority.label}优先级",
                                effectivePriority != TaskPriority.NONE,
                                Icons.Filled.Flag,
                            ) { priorityMenuExpanded = true }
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
                            QuickAddActionChip(
                                if (tagIds.isEmpty()) "标签" else "标签 ${tagIds.size}",
                                tagIds.isNotEmpty(),
                                Icons.AutoMirrored.Filled.Label,
                            ) { tagMenuExpanded = true }
                            DropdownMenu(
                                expanded = tagMenuExpanded,
                                onDismissRequest = { tagMenuExpanded = false },
                                modifier = Modifier.heightIn(max = 360.dp),
                            ) {
                                if (tagOptions.isEmpty()) {
                                    DropdownMenuItem(
                                        text = { Text("此清单还没有标签") },
                                        onClick = { tagMenuExpanded = false; showNewTagDialog = true },
                                    )
                                } else {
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
                        }
                        Box {
                            QuickAddActionChip(
                                selectedCategory?.name ?: "分类",
                                categoryId.isNotBlank(),
                                Icons.Filled.Tune,
                            ) { categoryMenuExpanded = true }
                            DropdownMenu(
                                expanded = categoryMenuExpanded,
                                onDismissRequest = { categoryMenuExpanded = false },
                                modifier = Modifier.heightIn(max = 360.dp),
                            ) {
                                categories.forEach { category ->
                                    DropdownMenuItem(
                                        text = { Text(category.name) },
                                        onClick = { categoryId = category.id; categoryMenuExpanded = false },
                                    )
                                }
                            }
                        }
                        Box {
                            QuickAddActionChip(projectDisplayName(selectedProject), projectId != "inbox", Icons.Filled.FolderOpen) {
                                projectMenuExpanded = true
                            }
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
                            Box {
                                QuickAddActionChip(
                                    if (effectiveReminderTime.isBlank()) "提醒" else effectiveReminderTime,
                                    effectiveReminderTime.isNotBlank(),
                                    Icons.Filled.Notifications,
                                ) {
                                    showReminderTimePicker = true
                                }
                            }
                    }
                    if (effectiveReminderTime.isNotBlank()) {
                        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                            Text(
                                "提醒于 ${effectiveDueDate.ifBlank { Task.today() }} $effectiveReminderTime",
                                modifier = Modifier.weight(1f),
                                color = Blue,
                                fontSize = 12.sp,
                            )
                            TextButton(
                                onClick = {
                                    selectedReminderTime = ""
                                    suppressParsedReminder = true
                                },
                                contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 4.dp, vertical = 0.dp),
                            ) { Text("清除提醒", fontSize = 11.sp) }
                        }
                    }
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End, verticalAlignment = Alignment.CenterVertically) {
                        TextButton(
                            enabled = parsedTitle.title.isNotBlank() && !saving,
                            onClick = { onMore(buildDraft(createParsedTags = true)) },
                        ) { Text("详细设置") }
                        Button(
                            enabled = parsedTitle.title.isNotBlank() && !saving,
                            onClick = { onQuickAdd(buildDraft(createParsedTags = true)) },
                            shape = RoundedCornerShape(14.dp),
                        ) { Text(if (saving) "添加中…" else "添加任务") }
                    }
                }
            }
        }
    }
    if (showDatePicker) {
        QuickDatePickerSheet(
            selectedDate = effectiveDueDate,
            onDismiss = { showDatePicker = false },
            onSelect = {
                selectedDate = it
                suppressParsedDate = true
                showDatePicker = false
            },
            onChooseRange = {
                showDatePicker = false
                onMore(buildDraft(createParsedTags = true))
            },
        )
    }
    if (showReminderTimePicker) {
        val hour = effectiveReminderTime.substringBefore(':').toIntOrNull() ?: 9
        val minute = effectiveReminderTime.substringAfter(':', "0").toIntOrNull() ?: 0
        QhTimePickerDialog(
            initialHour = hour,
            initialMinute = minute,
            onSelect = { selectedHour, selectedMinute ->
                selectedReminderTime = "%02d:%02d".format(selectedHour, selectedMinute)
                suppressParsedReminder = true
                showReminderTimePicker = false
            },
            onDismiss = { showReminderTimePicker = false },
            title = "提醒时间",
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
    val interactionSource = remember { MutableInteractionSource() }
    val haptic = LocalHapticFeedback.current
    Surface(
        modifier = Modifier
            .heightIn(min = 48.dp)
            .clip(RoundedCornerShape(20.dp))
            .pressScale(interactionSource, pressedScale = 0.96f)
            .clickable(
                interactionSource = interactionSource,
                indication = null,
            ) {
                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                onClick()
            },
        color = if (selected) BlueSoft else MaterialTheme.colorScheme.surfaceVariant,
        shape = RoundedCornerShape(20.dp),
    ) {
        Row(
            modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp),
            horizontalArrangement = Arrangement.spacedBy(5.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (icon != null) Icon(icon, contentDescription = null, tint = if (selected) Blue else Muted, modifier = Modifier.size(16.dp))
            Text(label, color = if (selected) Blue else MutedStrong, style = MaterialTheme.typography.labelLarge, maxLines = 1)
        }
    }
}
