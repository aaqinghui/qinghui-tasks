// Full-screen preview of an unsaved appearance draft. It mounts the real theme and scene
// components (matrix, board, menus, editor, search and quick-add) with synthetic data, so the
// preview exercises production composition instead of a static mock.
// The dialog is edge-to-edge; status/navigation icon contrast is derived from the draft
// surface, and no preference is written. Harmony mirror: components/AppearanceDraftPreview.ets.
package com.qinghui.tasks.appearance

import com.qinghui.tasks.design.qhAccentContentColor
import androidx.compose.foundation.shape.CircleShape
import com.qinghui.tasks.design.qhActionFill
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.DialogWindowProvider
import androidx.core.view.WindowCompat
import com.qinghui.tasks.AppTextSize
import com.qinghui.tasks.Canvas
import com.qinghui.tasks.HighRed
import com.qinghui.tasks.Ink
import com.qinghui.tasks.Line
import com.qinghui.tasks.MatrixBoard
import com.qinghui.tasks.MutedStrong
import com.qinghui.tasks.QinghuiTheme
import com.qinghui.tasks.SearchInputAndScope
import com.qinghui.tasks.Surface
import com.qinghui.tasks.ThemeMode
import com.qinghui.tasks.ThemePalette
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskPriority
import com.qinghui.tasks.design.QhBottomBar
import com.qinghui.tasks.design.QhBottomBarItem
import com.qinghui.tasks.design.QhButton
import com.qinghui.tasks.design.QhButtonVariant
import com.qinghui.tasks.design.QhCalendarYearView
import com.qinghui.tasks.design.QhCheckbox
import com.qinghui.tasks.design.QhDropdownMenuItem
import com.qinghui.tasks.design.QhFilterOption
import com.qinghui.tasks.design.QhFilterSection
import com.qinghui.tasks.design.QhIcon
import com.qinghui.tasks.design.QhIconButton
import com.qinghui.tasks.design.QhIcons
import com.qinghui.tasks.design.QhLinearProgressIndicator
import com.qinghui.tasks.design.QhOutlinedTextField
import com.qinghui.tasks.design.QhRadioButton
import com.qinghui.tasks.design.QhRadius
import com.qinghui.tasks.design.QhRowDivider
import com.qinghui.tasks.design.QhSettingsSectionTitle as SettingsSectionTitle
import com.qinghui.tasks.design.QhSettingsSurface as SettingsSurface
import com.qinghui.tasks.design.QhSheetSurface
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.interaction.QhControlPolicy
import com.qinghui.tasks.design.QhSwitch
import com.qinghui.tasks.design.QhTextButton
import com.qinghui.tasks.design.QhTopAppBar
import com.qinghui.tasks.design.qhTimelineHourHeight
import java.time.LocalDate

@Composable
internal fun AppearanceDraftPreview(
    draft: AppearanceConfig,
    deviceMode: ThemeMode,
    deviceBrand: ThemePalette,
    textSize: AppTextSize,
    dynamicColor: Boolean,
    scene: String,
    onScene: (String) -> Unit,
    onDismiss: () -> Unit,
) {
    val context = LocalContext.current
    val catalog = remember(context) { AppearanceCatalog.get(context) }
    val definition = catalog.scenes.getValue(scene)
    // Mount the real theme with the draft rules so previews exercise the same inheritance and
    // scene scope as production.
    QinghuiTheme(
        themeMode = draft.mode ?: deviceMode,
        palette = draft.brand ?: deviceBrand,
        textSize = textSize,
        dynamicColor = dynamicColor,
        appearance = draft,
        preview = true,
    ) {
        QhAppearanceScene(scene) {
            Dialog(
                onDismissRequest = onDismiss,
                properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false),
            ) {
                val view = LocalView.current
                val light = Ink.luminance() < 0.5f
                // The preview is its own window; mirror the draft surface onto system bar icons.
                SideEffect {
                    val window = (view.parent as? DialogWindowProvider)?.window ?: return@SideEffect
                    WindowCompat.getInsetsController(window, view).apply {
                        isAppearanceLightStatusBars = light
                        isAppearanceLightNavigationBars = light
                    }
                }
                Column(
                    Modifier.fillMaxSize().background(Canvas)
                        .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal))
                        .testTag("appearance-preview"),
                ) {
                    QhTopAppBar(
                        title = { Text("草稿预览 · ${presetLabel(draft.preset)}") },
                        navigationIcon = {
                            QhIconButton(onClick = onDismiss) {
                                QhIcon(QhIcons.AutoMirrored.Filled.ArrowBack, "返回编辑外观")
                            }
                        },
                    )
                    AppearancePick("预览场景", definition.label, catalog.scenes.mapValues { it.value.label }, onScene)
                    Column(
                        Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(QhSpacing.sm),
                        verticalArrangement = Arrangement.spacedBy(QhSpacing.xs),
                    ) {
                        androidx.compose.runtime.key(scene) {
                            DraftSpecimen(scene, definition)
                        }
                    }
                    DraftNavigation()
                }
            }
        }
    }
}

@Composable
private fun DraftSpecimen(scene: String, definition: AppearanceScene) {
    when (scene) {
        "editor" -> DraftEditor()
        "matrix" -> {
            val tasks = remember {
                val today = LocalDate.now().toString()
                listOf(
                    Task(id = "preview-matrix-1", title = "确认评审时间", dueDate = today, priority = TaskPriority.HIGH),
                    Task(id = "preview-matrix-2", title = "更新下周清单", priority = TaskPriority.HIGH),
                    Task(id = "preview-matrix-3", title = "领取演示物料", dueDate = today),
                    Task(id = "preview-matrix-4", title = "整理参考图片"),
                )
            }
            Box(Modifier.height(340.dp)) { MatrixBoard(tasks, "draft", {}) }
        }
        "board" -> DraftBoard()
        "menu", "todaymenu", "calmenu", "caldisplay" -> DraftMenu(scene)
        "search" -> DraftSearch()
        "confirm" -> DraftConfirmation()
        "quick" -> DraftQuickAdd()
        "year" -> Box(Modifier.height(360.dp)) {
            QhCalendarYearView("2030-04-15", "2030", emptyList(), {})
        }
        "calendar", "date" -> DraftMonth(scene)
        "timeline", "time" -> DraftTimeline()
        "filter" -> DraftFilters()
        "controls" -> DraftControls()
        else -> DraftGroupRows(scene, definition)
    }
}

@Composable
private fun DraftEditor() {
    val top = qhLayout(QhLayout.Actions) == "top"
    var checked by remember { mutableStateOf(false) }
    var title by remember { mutableStateOf("整理周会提纲") }
    val action: @Composable () -> Unit = {
        QhButton({}, Modifier.fillMaxWidth().testTag("preview-editor-save")) { Text("保存任务") }
    }
    QhTopAppBar({ Text("编辑任务") }, includeStatusBarInset = false)
    if (top) action()
    QhOutlinedTextField(title, { title = it }, Modifier.fillMaxWidth(), label = { Text("任务标题") })
    SettingsSurface {
        Column(Modifier.padding(QhSpacing.sm)) {
            for (slot in qhOrder("editor")) {
                when (slot) {
                    "checklist" -> {
                        SettingsSectionTitle("待办")
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            QhCheckbox(checked, { checked = it })
                            Text("记录待讨论的问题")
                        }
                    }
                    "schedule" -> {
                        SettingsSectionTitle("安排与提醒")
                        Text("今天 09:30 · 提前 10 分钟")
                    }
                    "tags" -> {
                        SettingsSectionTitle("标签及更多属性")
                        Text("#工作")
                    }
                }
            }
        }
    }
    if (!top) action()
}

@Composable
private fun DraftNavigation() {
    var selected by remember { mutableStateOf("任务") }
    QhBottomBar(
        listOf(
            QhBottomBarItem("任务", "任务", QhIcons.Outlined.Checklist),
            QhBottomBarItem("矩阵", "矩阵", QhIcons.Outlined.GridView),
            QhBottomBarItem("日历", "日历", QhIcons.Outlined.CalendarMonth),
        ),
        selected, { selected = it },
    )
}

@Composable
private fun DraftBoard() {
    val shape = qhStyle(QhRole.Column).shape(QhRadius.lg)
    val lanes = listOf("待处理" to "准备会议", "进行中" to "整理素材", "已完成" to "核对日程")
    val section: @Composable (Pair<String, String>, Modifier) -> Unit = { (name, task), modifier ->
        Column(
            modifier.background(qhStyle(QhRole.Column).accent?.soft ?: Line, shape)
                .padding(QhSpacing.xs),
            verticalArrangement = Arrangement.spacedBy(QhSpacing.xs),
        ) {
            Text(name, style = MaterialTheme.typography.titleSmall)
            SettingsSurface { Text(task, Modifier.fillMaxWidth().padding(QhSpacing.xs), color = Ink) }
        }
    }
    if (qhBoardUsesSections()) {
        Column(verticalArrangement = Arrangement.spacedBy(QhSpacing.xs)) {
            lanes.forEach { section(it, Modifier.fillMaxWidth()) }
        }
    } else {
        Row(horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs)) {
            lanes.forEach { section(it, Modifier.weight(1f)) }
        }
    }
}

@Composable
private fun DraftMenu(scene: String) {
    var expanded by remember { mutableStateOf(true) }
    var sub by remember { mutableStateOf(scene == "caldisplay") }
    val bottom = qhMenuUsesBottom()
    val style = qhStyle(QhRole.Menu)
    Column(Modifier.fillMaxWidth()) {
        QhTopAppBar(
            title = { Text(if (scene.startsWith("cal")) "日历" else "工作清单") },
            actions = {
                QhIconButton(onClick = { expanded = !expanded }) { QhIcon(QhIcons.Filled.MoreVert, "更多操作") }
            },
            includeStatusBarInset = false,
        )
        Box(Modifier.fillMaxWidth().heightIn(min = 220.dp)) {
            if (expanded) {
                val options: @Composable () -> Unit = {
                    if (sub) {
                        QhDropdownMenuItem({ Text("返回视图与显示") }, { sub = false })
                        QhDropdownMenuItem({ Text("日程月历 ✓") }, { expanded = false })
                    } else {
                        val calendar = scene.startsWith("cal")
                        QhDropdownMenuItem({ Text(if (calendar) "回到今天" else "多选任务") }, { expanded = false })
                        QhDropdownMenuItem({ Text(if (calendar) "视图与显示" else "排序方式 · 日期") }, { sub = true })
                    }
                }
                if (bottom) {
                    QhSheetSurface(Modifier.align(Alignment.BottomCenter).fillMaxWidth().testTag("preview-menu-bottom")) { options() }
                } else {
                    Column(
                        Modifier.align(Alignment.TopEnd).widthIn(max = 220.dp)
                            .background(style.accent?.soft ?: Surface, style.shape(QhRadius.lg))
                            .testTag("preview-menu-anchor"),
                    ) { options() }
                }
            }
        }
    }
}

@Composable
private fun DraftSearch() {
    var query by remember { mutableStateOf("周会") }
    var all by remember { mutableStateOf(true) }
    SearchInputAndScope(query, all, { query = it }) { all = it }
    SettingsSurface {
        Column(Modifier.padding(QhSpacing.sm)) {
            for (slot in qhOrder("search")) {
                if (slot == "group1") {
                    SettingsSectionTitle("任务")
                    Text("整理周会提纲 · 工作清单")
                    QhRowDivider()
                    SettingsSectionTitle("清单")
                    Text("周会记录")
                } else {
                    SettingsSectionTitle("标签")
                    Text("#周会")
                }
            }
        }
    }
}

@Composable
private fun DraftConfirmation() {
    var choice by remember { mutableStateOf("") }
    val primary: @Composable () -> Unit = { QhButton({ choice = "已确认" }, variant = QhButtonVariant.Danger) { Text("删除") } }
    val cancel: @Composable () -> Unit = { QhTextButton({ choice = "已取消" }) { Text("取消") } }
    val style = qhStyle(QhRole.Dialog)
    Column(
        Modifier.fillMaxWidth().background(style.accent?.soft ?: Surface, style.shape(QhRadius.lg))
            .padding(style.space(QhSpacing.md)),
        verticalArrangement = Arrangement.spacedBy(QhSpacing.xs),
    ) {
        Text("删除任务？", style = MaterialTheme.typography.titleLarge)
        Text("可在最近删除中恢复。", color = MutedStrong)
        if (choice.isNotEmpty()) Text(choice, color = MutedStrong)
        if (qhConfirmationUsesStack()) {
            Column(Modifier.align(Alignment.End), horizontalAlignment = Alignment.End) { primary(); cancel() }
        } else {
            Row(Modifier.align(Alignment.End), horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs)) { cancel(); primary() }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun DraftQuickAdd() {
    var title by remember { mutableStateOf("核对下周的日程") }
    val wide = qhQuickUsesWideAction()
    val add: @Composable (Modifier) -> Unit = { modifier ->
        QhButton({}, modifier) { Text("添加任务") }
    }
    QhSheetSurface {
        Column(Modifier.fillMaxWidth().padding(QhSpacing.sm), verticalArrangement = Arrangement.spacedBy(QhSpacing.xs)) {
            QhOutlinedTextField(title, { title = it }, Modifier.fillMaxWidth(), label = { Text("新增任务") })
            FlowRow(horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs)) {
                QhIconButton({}) { QhIcon(QhIcons.Filled.CalendarMonth, "日期") }
                QhIconButton({}) { QhIcon(QhIcons.Filled.FolderOpen, "清单") }
                QhIconButton({}) { QhIcon(QhIcons.Filled.Flag, "优先级") }
            }
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                add(if (wide) Modifier.fillMaxWidth() else Modifier)
            }
        }
    }
}

@Composable
private fun DraftMonth(scene: String) {
    val left = qhMonthDatesStartAligned()
    val style = qhStyle(QhRole.Date)
    val order = qhOrder(scene).ifEmpty { listOf("grid") }
    for (slot in order) {
        if (slot == "summary") {
            Text("四月 · 2 项待完成", Modifier.padding(QhSpacing.xs), color = MutedStrong)
        } else {
            SettingsSurface {
                Column(Modifier.padding(QhSpacing.xs)) {
                    val start = if (left) Alignment.CenterStart else Alignment.Center
                    Row {
                        listOf("一", "二", "三", "四", "五", "六", "日").forEach {
                            Box(Modifier.weight(1f).height(32.dp), contentAlignment = start) { Text(it, color = MutedStrong) }
                        }
                    }
                    Row {
                        (15..21).forEach { date ->
                            Box(Modifier.weight(1f).height(52.dp), contentAlignment = start) {
                                Text(
                                    date.toString(),
                                    Modifier.background(
                                        if (date == 15) style.accent?.fill ?: qhActionFill() else Surface,
                                        if (style.customRadius) style.shape(QhRadius.chip) else CircleShape,
                                    ).padding(QhSpacing.xxs),
                                    color = if (date == 15) qhAccentContentColor(style.accent?.fill ?: qhActionFill()) else Ink,
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun DraftTimeline() {
    val height = qhTimelineHourHeight(LocalDensity.current.fontScale >= QhControlPolicy.largeFontScale)
    SettingsSurface {
        Column(Modifier.padding(QhSpacing.xs)) {
            for (hour in 8..11) {
                com.qinghui.tasks.design.QhHorizontalDivider()
                Row(Modifier.fillMaxWidth().height(height), verticalAlignment = Alignment.Top) {
                    Text("$hour:00", Modifier.padding(QhSpacing.xs), color = MutedStrong)
                    if (hour == 9 || hour == 10) {
                        val style = qhStyle(QhRole.Event)
                        Text(
                            if (hour == 9) "排期会议" else "核对清单",
                            Modifier.padding(top = height / 5).background(
                                style.accent?.soft ?: com.qinghui.tasks.BlueSoft, style.shape(QhRadius.sm),
                            ).padding(QhSpacing.xs),
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun DraftFilters() {
    var selected by remember { mutableStateOf("工作清单") }
    val top = qhLayout(QhLayout.Actions) == "top"
    val apply: @Composable () -> Unit = { QhButton({}) { Text("应用") } }
    QhSheetSurface {
        Column(Modifier.padding(QhSpacing.sm), verticalArrangement = Arrangement.spacedBy(QhSpacing.sm)) {
            if (top) apply()
            for (slot in qhOrder("filter")) {
                val (heading, options) = when (slot) {
                    "project" -> "清单" to listOf("工作清单", "生活清单")
                    "tag" -> "标签" to listOf("#周会", "#采购")
                    else -> "优先级" to listOf("高", "中", "低")
                }
                QhFilterSection(heading) {
                    options.forEach { QhFilterOption(it, selected == it) { selected = it } }
                }
            }
            if (!top) apply()
        }
    }
}

@Composable
private fun DraftControls() {
    var checked by remember { mutableStateOf(true) }
    var selected by remember { mutableStateOf(false) }
    var value by remember { mutableStateOf("") }
    for (slot in qhOrder("controls")) {
        when (slot) {
            "choices" -> Row(verticalAlignment = Alignment.CenterVertically) {
                QhCheckbox(checked, { checked = it })
                QhRadioButton(selected, { selected = !selected })
                QhSwitch(checked, { checked = it })
            }
            "feedback" -> QhLinearProgressIndicator(progress = 0.6f)
            "input" -> QhOutlinedTextField(
                value, { value = it }, Modifier.fillMaxWidth(), label = { Text("任务标题") }, isError = value.isBlank(),
            )
        }
    }
}

@Composable
private fun DraftGroupRows(scene: String, definition: AppearanceScene) {
    SettingsSurface {
        Column(Modifier.padding(QhSpacing.sm)) {
            val order = qhOrder(scene)
            if (order.isEmpty()) {
                SettingsSectionTitle(definition.label)
                Text("每周例会", color = Ink)
            }
            order.forEachIndexed { index, key ->
                if (index > 0) QhRowDivider()
                SettingsSectionTitle(definition.slots.getValue(key))
                Text(if (index == 0) "整理周会提纲" else "核对本周安排", color = Ink)
            }
        }
    }
}
