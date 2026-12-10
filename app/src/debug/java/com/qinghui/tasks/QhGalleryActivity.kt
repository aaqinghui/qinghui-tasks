// Debug-only component gallery. It is not a product entry and reads no user data; it exists to
// review Qh* variants, themes and control sizes against the HarmonyOS Gallery page. When a shared
// component variant is added, extend both galleries so parity can be checked side by side.
package com.qinghui.tasks

import android.content.Context
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.Density
import com.qinghui.tasks.data.EXTERNAL_CALENDAR_ID_PREFIX
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskPriority
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.design.QhAlertDialog
import com.qinghui.tasks.design.QhBottomBar
import com.qinghui.tasks.design.QhBottomBarItem
import com.qinghui.tasks.design.QhButton
import com.qinghui.tasks.design.QhButtonVariant
import com.qinghui.tasks.design.QhCheckbox
import com.qinghui.tasks.design.QhChip
import com.qinghui.tasks.design.QhChipVariant
import com.qinghui.tasks.design.QhCircularProgressIndicator
import com.qinghui.tasks.design.QhDatePickerDialog
import com.qinghui.tasks.design.QhEmptyState
import com.qinghui.tasks.design.QhFloatingActionButton
import com.qinghui.tasks.design.QhHorizontalDivider
import com.qinghui.tasks.design.QhIcon as Icon
import com.qinghui.tasks.design.QhIconButton
import com.qinghui.tasks.design.QhIcons as Icons
import com.qinghui.tasks.design.QhLinearProgressIndicator
import com.qinghui.tasks.design.QhMenu
import com.qinghui.tasks.design.QhMenuOption
import com.qinghui.tasks.design.QhMenuSection
import com.qinghui.tasks.design.QhMenuSubmenu
import com.qinghui.tasks.design.QhOutlinedTextField
import com.qinghui.tasks.design.QhRadioButton
import com.qinghui.tasks.design.QhSectionHeader
import com.qinghui.tasks.design.QhSheetSurface
import com.qinghui.tasks.design.QhSnackbar
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.QhSwitch
import com.qinghui.tasks.design.QhTaskCheckbox
import com.qinghui.tasks.design.QhTaskRow
import com.qinghui.tasks.design.QhTextButton
import com.qinghui.tasks.design.QhTextButtonVariant
import com.qinghui.tasks.design.QhTimePickerDialog
import com.qinghui.tasks.design.QhTopAppBar
import org.json.JSONObject
import java.time.LocalDate

class QhGalleryActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val galleryData = runCatching { loadGalleryData(applicationContext) }
            .getOrElse { error ->
                setContent {
                    Text(
                        "无法读取 qh_gallery_data.json：${error.message}",
                        modifier = Modifier.fillMaxSize().padding(QhSpacing.xl),
                        color = com.qinghui.tasks.HighRed,
                    )
                }
                return
            }
        setContent {
            val systemDark = isSystemInDarkTheme()
            var dark by rememberSaveable { mutableStateOf(systemDark) }
            var palette by rememberSaveable { mutableStateOf(ThemePalette.Qinghui) }
            QinghuiTheme(
                themeMode = if (dark) ThemeMode.Dark else ThemeMode.Light,
                palette = palette,
                textSize = AppTextSize.Standard,
                dynamicColor = false,
            ) {
                GalleryScreen(
                    data = galleryData,
                    dark = dark,
                    onToggleTheme = { dark = !dark },
                    palette = palette,
                    onChangePalette = {
                        palette = if (palette == ThemePalette.Qinghui) ThemePalette.Ocean else ThemePalette.Qinghui
                    },
                )
            }
        }
    }
}

@Composable
private fun GalleryScreen(
    data: GalleryData,
    dark: Boolean,
    onToggleTheme: () -> Unit,
    palette: ThemePalette,
    onChangePalette: () -> Unit,
) {
    var showDatePicker by rememberSaveable { mutableStateOf(false) }
    var showTimePicker by rememberSaveable { mutableStateOf(false) }
    var showDeleteDialog by rememberSaveable { mutableStateOf(false) }
    val today = remember { LocalDate.of(2026, 11, 17) }
    Column(Modifier.fillMaxSize().background(Canvas)) {
        QhTopAppBar(
            title = {
                Column {
                    Text("Qh Gallery", color = Ink, style = MaterialTheme.typography.titleLarge)
                    Text(
                        "390 × 844 组件基线 · ${if (dark) "深色" else "浅色"}",
                        color = Muted,
                        style = MaterialTheme.typography.labelMedium,
                        maxLines = 1,
                    )
                }
            },
            actions = {
                QhTextButton(onClick = onToggleTheme) {
                    Text(if (dark) "浅色" else "深色")
                }
                QhIconButton(onClick = onToggleTheme) {
                    Icon(
                        if (dark) Icons.Filled.LightMode else Icons.Filled.DarkMode,
                        contentDescription = "切换浅色或深色主题",
                    )
                }
            },
        )
        LazyColumn(
            modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(
                start = QhSpacing.md,
                end = QhSpacing.md,
                top = QhSpacing.xs,
                bottom = QhSpacing.xxl,
            ),
            verticalArrangement = Arrangement.spacedBy(QhSpacing.md),
        ) {
            item {
                Text(
                    "固定测试文案来自 design/parity/gallery-data.json；顺序与 components.json 一致。",
                    color = MutedStrong,
                    style = MaterialTheme.typography.bodySmall,
                )
            }
            item { GalleryButtonBlock(data) }
            item { GalleryTextButtonBlock(data) }
            item { GalleryIconButtonBlock() }
            item { GalleryMenuBlock(palette, onChangePalette) }
            item { GalleryFabBlock() }
            item { GalleryChipBlock(data) }
            item { GalleryTaskCheckboxBlock() }
            item { GalleryCheckboxBlock() }
            item { GallerySwitchBlock() }
            item { GalleryRadioBlock() }
            item { GalleryTextFieldBlock(data) }
            item { GalleryTopAppBarBlock() }
            item { GalleryBottomBarBlock() }
            item { GalleryDialogBlock(data, onOpen = { showDeleteDialog = true }) }
            item { GallerySheetBlock() }
            item { GallerySnackbarBlock(data) }
            item { GalleryProgressBlock() }
            item { GalleryDividerBlock() }
            item { GalleryTaskRowBlock(data) }
            item { GallerySectionHeaderBlock(data) }
            item { GalleryEmptyStateBlock(data) }
            item {
                GalleryComponent("QhDatePickerDialog") {
                    GalleryState("default / selected") {
                        QhButton(onClick = { showDatePicker = true }) { Text("打开日期选择器") }
                    }
                    GalleryState("disabled") {
                        QhButton(onClick = {}, enabled = false) { Text("不可用日期") }
                    }
                }
            }
            item {
                GalleryComponent("QhTimePickerDialog") {
                    GalleryState("default / selected") {
                        QhButton(onClick = { showTimePicker = true }) { Text("打开时间选择器") }
                    }
                    GalleryState("disabled") {
                        QhButton(onClick = {}, enabled = false) { Text("不可用时间") }
                    }
                }
            }
        }
    }
    if (showDatePicker) {
        QhDatePickerDialog(
            initialDate = today,
            onSelect = { showDatePicker = false },
            onDismiss = { showDatePicker = false },
        )
    }
    if (showTimePicker) {
        QhTimePickerDialog(
            initialHour = 18,
            initialMinute = 30,
            onSelect = { _, _ -> showTimePicker = false },
            onDismiss = { showTimePicker = false },
        )
    }
    if (showDeleteDialog) {
        QhAlertDialog(
            onDismissRequest = { showDeleteDialog = false },
            title = { Text(data.dialog.title) },
            text = { Text(data.dialog.body) },
            confirmButton = {
                QhButton(
                    onClick = { showDeleteDialog = false },
                    variant = QhButtonVariant.Danger,
                ) {
                    Text(data.dialog.confirm)
                }
            },
            dismissButton = {
                QhTextButton(onClick = { showDeleteDialog = false }) {
                    Text(data.dialog.cancel)
                }
            },
        )
    }
}

@Composable
private fun GalleryButtonBlock(data: GalleryData) {
    GalleryComponent("QhButton") {
        GalleryState("primary / secondary / danger") {
            GalleryHorizontal {
                QhButton(onClick = {}) { Text(data.buttons.primary) }
                QhButton(onClick = {}, variant = QhButtonVariant.Secondary) { Text(data.buttons.secondary) }
                QhButton(onClick = {}, variant = QhButtonVariant.Danger) { Text(data.buttons.danger) }
            }
        }
        GalleryState("pressed / disabled / loading") {
            GalleryHorizontal {
                QhButton(onClick = {}, forcePressed = true) { Text(data.buttons.primary) }
                QhButton(onClick = {}, enabled = false) { Text(data.buttons.primary) }
                QhButton(onClick = {}, loading = true) { Text(data.buttons.loading) }
            }
        }
    }
}

@Composable
private fun GalleryTextButtonBlock(data: GalleryData) {
    GalleryComponent("QhTextButton") {
        GalleryState("default / danger") {
            GalleryHorizontal {
                QhTextButton(onClick = {}) { Text(data.buttons.text) }
                QhTextButton(onClick = {}, variant = QhTextButtonVariant.Danger) {
                    Text(data.buttons.danger)
                }
            }
        }
        GalleryState("pressed / disabled") {
            GalleryHorizontal {
                QhTextButton(onClick = {}, forcePressed = true) { Text(data.buttons.text) }
                QhTextButton(onClick = {}, enabled = false) { Text(data.buttons.text) }
            }
        }
    }
}

@Composable
private fun GalleryIconButtonBlock() {
    GalleryComponent("QhIconButton") {
        GalleryState("default / pressed / disabled") {
            GalleryHorizontal {
                QhIconButton(onClick = {}) { Icon(Icons.Filled.Add, contentDescription = "添加") }
                QhIconButton(onClick = {}, forcePressed = true) {
                    Icon(Icons.Filled.Add, contentDescription = "添加按压态")
                }
                QhIconButton(onClick = {}, enabled = false) {
                    Icon(Icons.Filled.Add, contentDescription = "添加禁用态")
                }
            }
        }
    }
}

@Composable
private fun GalleryMenuBlock(palette: ThemePalette, onChangePalette: () -> Unit) {
    var largeText by rememberSaveable { mutableStateOf(false) }
    var sort by rememberSaveable { mutableStateOf("手动") }
    val density = LocalDensity.current
    GalleryComponent("QhMenu") {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Column(Modifier.weight(1f)) {
                QhTextButton(onClick = onChangePalette) { Text("品牌色 · ${palette.title}") }
                QhTextButton(onClick = { largeText = !largeText }) {
                    Text(if (largeText) "恢复系统字号" else "预览 200% 字号")
                }
            }
            CompositionLocalProvider(
                LocalDensity provides if (largeText) Density(density.density, 2f) else density,
            ) {
                QhMenu(
                    buttonDescription = "打开菜单示例",
                    sections = listOf(
                        QhMenuSection(
                            listOf(
                                QhMenuOption("重置排序", Icons.Filled.Refresh) { sort = "手动" },
                                QhMenuOption("多选任务", Icons.Filled.Checklist, enabled = false) {},
                            ),
                        ),
                    ),
                    submenu = QhMenuSubmenu(
                        label = "排序方式",
                        icon = Icons.Filled.Sort,
                        value = sort,
                        sections = listOf(
                            QhMenuSection(
                                listOf("手动", "日期", "创建时间").map { option ->
                                    QhMenuOption(option, selected = sort == option) { sort = option }
                                },
                            ),
                        ),
                    ),
                )
            }
        }
    }
}

@Composable
private fun GalleryFabBlock() {
    GalleryComponent("QhFloatingActionButton") {
        GalleryState("default / pressed / disabled") {
            GalleryHorizontal {
                QhFloatingActionButton(onClick = {}) {
                    Icon(Icons.Filled.Add, contentDescription = "新建")
                }
                QhFloatingActionButton(onClick = {}, forcePressed = true) {
                    Icon(Icons.Filled.Add, contentDescription = "新建按压态")
                }
                QhFloatingActionButton(onClick = {}, enabled = false) {
                    Icon(Icons.Filled.Add, contentDescription = "新建禁用态")
                }
            }
        }
    }
}

@Composable
private fun GalleryChipBlock(data: GalleryData) {
    GalleryComponent("QhChip") {
        GalleryState("filter / category / priority") {
            GalleryHorizontal {
                QhChip(
                    label = data.chips.filter,
                    selected = true,
                    onClick = {},
                )
                QhChip(
                    label = data.chips.category,
                    selected = true,
                    onClick = {},
                    variant = QhChipVariant.Category,
                    accentColor = Color(0xFFE26966),
                )
                QhChip(
                    label = data.chips.priority,
                    selected = true,
                    onClick = {},
                    variant = QhChipVariant.Priority,
                )
            }
        }
        GalleryState("default / pressed / disabled") {
            GalleryHorizontal {
                QhChip(label = data.chips.tag, selected = false, onClick = {})
                QhChip(label = data.chips.tag, selected = false, onClick = {}, forcePressed = true)
                QhChip(label = data.chips.tag, selected = false, onClick = {}, enabled = false)
            }
        }
    }
}

@Composable
private fun GalleryTaskCheckboxBlock() {
    GalleryComponent("QhTaskCheckbox") {
        GalleryState("unchecked / checked / indeterminate / pressed / disabled") {
            GalleryHorizontal {
                QhTaskCheckbox(checked = false, onCheckedChange = {})
                QhTaskCheckbox(checked = true, onCheckedChange = {})
                QhTaskCheckbox(checked = false, onCheckedChange = {}, indeterminate = true)
                QhTaskCheckbox(checked = false, onCheckedChange = {}, forcePressed = true)
                QhTaskCheckbox(checked = true, onCheckedChange = {}, enabled = false)
            }
        }
    }
}

@Composable
private fun GalleryCheckboxBlock() {
    GalleryComponent("QhCheckbox") {
        GalleryState("unchecked / checked / indeterminate / pressed / disabled") {
            GalleryHorizontal {
                QhCheckbox(checked = false, onCheckedChange = {})
                QhCheckbox(checked = true, onCheckedChange = {})
                QhCheckbox(checked = false, onCheckedChange = {}, indeterminate = true)
                QhCheckbox(checked = false, onCheckedChange = {}, forcePressed = true)
                QhCheckbox(checked = true, onCheckedChange = {}, enabled = false)
            }
        }
    }
}

@Composable
private fun GallerySwitchBlock() {
    GalleryComponent("QhSwitch") {
        GalleryState("off / on / pressed / disabled") {
            GalleryHorizontal {
                QhSwitch(checked = false, onCheckedChange = {})
                QhSwitch(checked = true, onCheckedChange = {})
                QhSwitch(checked = true, onCheckedChange = {}, forcePressed = true)
                QhSwitch(checked = true, onCheckedChange = {}, enabled = false)
            }
        }
    }
}

@Composable
private fun GalleryRadioBlock() {
    GalleryComponent("QhRadioButton") {
        GalleryState("unchecked / checked / pressed / disabled") {
            GalleryHorizontal {
                QhRadioButton(selected = false, onClick = {})
                QhRadioButton(selected = true, onClick = {})
                QhRadioButton(selected = false, onClick = {}, forcePressed = true)
                QhRadioButton(selected = true, onClick = {}, enabled = false)
            }
        }
    }
}

@Composable
private fun GalleryTextFieldBlock(data: GalleryData) {
    GalleryComponent("QhTextField") {
        GalleryState("singleLine / multiLine") {
            Column(verticalArrangement = Arrangement.spacedBy(QhSpacing.xs)) {
                QhOutlinedTextField(
                    value = data.fields.title,
                    onValueChange = {},
                    modifier = Modifier.fillMaxWidth(),
                    placeholder = { Text(data.fields.placeholder) },
                    singleLine = true,
                )
                QhOutlinedTextField(
                    value = data.fields.note,
                    onValueChange = {},
                    modifier = Modifier.fillMaxWidth(),
                    minLines = 2,
                    maxLines = 3,
                )
            }
        }
        GalleryState("error / disabled") {
            Column(verticalArrangement = Arrangement.spacedBy(QhSpacing.xs)) {
                QhOutlinedTextField(
                    value = "",
                    onValueChange = {},
                    modifier = Modifier.fillMaxWidth(),
                    placeholder = { Text(data.fields.placeholder) },
                    supportingText = { Text(data.fields.error) },
                    isError = true,
                    singleLine = true,
                )
                QhOutlinedTextField(
                    value = data.fields.title,
                    onValueChange = {},
                    modifier = Modifier.fillMaxWidth(),
                    enabled = false,
                    singleLine = true,
                )
            }
        }
    }
}

@Composable
private fun GalleryTopAppBarBlock() {
    GalleryComponent("QhTopAppBar") {
        GalleryState("root / detail / search") {
            Column(verticalArrangement = Arrangement.spacedBy(QhSpacing.xs)) {
                QhTopAppBar(
                    title = { Text("今天", color = Ink, fontWeight = FontWeight.Bold) },
                    navigationIcon = {
                        QhIconButton(onClick = {}) {
                            Icon(Icons.Filled.Menu, contentDescription = "打开导航")
                        }
                    },
                    includeStatusBarInset = false,
                )
                QhTopAppBar(
                    title = { Text("任务详情", color = Ink, fontWeight = FontWeight.Bold) },
                    navigationIcon = {
                        QhIconButton(onClick = {}) {
                            Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "返回")
                        }
                    },
                    includeStatusBarInset = false,
                )
                QhTopAppBar(
                    title = { Text("搜索", color = Ink, fontWeight = FontWeight.Bold) },
                    navigationIcon = {
                        QhIconButton(onClick = {}) {
                            Icon(Icons.Filled.Search, contentDescription = "搜索")
                        }
                    },
                    actions = {
                        QhIconButton(onClick = {}) {
                            Icon(Icons.Filled.Close, contentDescription = "关闭搜索")
                        }
                    },
                    includeStatusBarInset = false,
                )
            }
        }
    }
}

private enum class GalleryTab { Tasks, Matrix, Calendar }

@Composable
private fun GalleryBottomBarBlock() {
    GalleryComponent("QhBottomBar") {
        GalleryState("2–5 items / selected / pressed") {
            QhBottomBar(
                items = listOf(
                    QhBottomBarItem(GalleryTab.Tasks, "任务", Icons.Filled.Checklist),
                    QhBottomBarItem(GalleryTab.Matrix, "矩阵", Icons.Outlined.GridView),
                    QhBottomBarItem(GalleryTab.Calendar, "日历", Icons.Filled.CalendarMonth),
                ),
                selected = GalleryTab.Tasks,
                onSelect = {},
                includeNavigationBarInset = false,
            )
        }
    }
}

@Composable
private fun GalleryDialogBlock(data: GalleryData, onOpen: () -> Unit) {
    GalleryComponent("QhDialog") {
        GalleryState("info / confirm / danger") {
            Surface(
                modifier = Modifier.fillMaxWidth(),
                shape = RoundedCornerShape(22.dp),
                color = MaterialTheme.colorScheme.surface,
                tonalElevation = 0.dp,
            ) {
                Column(Modifier.padding(QhSpacing.lg), verticalArrangement = Arrangement.spacedBy(QhSpacing.sm)) {
                    Text(data.dialog.title, color = Ink, style = MaterialTheme.typography.titleLarge)
                    Text(data.dialog.body, color = MutedStrong, style = MaterialTheme.typography.bodyMedium)
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.End,
                    ) {
                        QhTextButton(onClick = {}) { Text(data.dialog.cancel) }
                        QhButton(onClick = onOpen, variant = QhButtonVariant.Danger) {
                            Text(data.dialog.confirm)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun GallerySheetBlock() {
    GalleryComponent("QhSheet") {
        GalleryState("quickAdd / filter / actions") {
            QhSheetSurface(modifier = Modifier.fillMaxWidth()) {
                Column(Modifier.padding(QhSpacing.lg), verticalArrangement = Arrangement.spacedBy(QhSpacing.sm)) {
                    Text("快速录入", color = Ink, style = MaterialTheme.typography.titleLarge)
                    Text("准备做什么？", color = Muted, style = MaterialTheme.typography.bodyLarge)
                    Row(horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs)) {
                        QhChip("今天", selected = true, onClick = {})
                        QhChip("工作", selected = false, onClick = {})
                    }
                }
            }
        }
    }
}

@Composable
private fun GallerySnackbarBlock(data: GalleryData) {
    GalleryComponent("QhSnackbar") {
        GalleryState("visible / action") {
            QhSnackbar(
                message = data.snackbar.message,
                actionLabel = data.snackbar.action,
            )
        }
    }
}

@Composable
private fun GalleryProgressBlock() {
    GalleryComponent("QhProgress") {
        GalleryState("linear determinate / indeterminate") {
            Column(verticalArrangement = Arrangement.spacedBy(QhSpacing.sm)) {
                QhLinearProgressIndicator(progress = 0.42f)
                QhLinearProgressIndicator(progress = null)
            }
        }
        GalleryState("circular") {
            QhCircularProgressIndicator()
        }
    }
}

@Composable
private fun GalleryDividerBlock() {
    GalleryComponent("QhDivider") {
        GalleryState("full / inset") {
            Column(verticalArrangement = Arrangement.spacedBy(QhSpacing.sm)) {
                QhHorizontalDivider()
                QhHorizontalDivider(Modifier.padding(horizontal = QhSpacing.lg))
            }
        }
    }
}

@Composable
private fun GalleryTaskRowBlock(data: GalleryData) {
    val categories = remember {
        listOf(
            TaskCategory("work", "工作", "#E26966", "🎯"),
            TaskCategory("life", "生活", "#4FAF91", "☘️"),
        )
    }
    val projects = remember { TaskProject.defaultProjects }
    val tasks = remember(data) { data.tasks.mapIndexed { index, item -> item.toTask(index) } }
    GalleryComponent("QhTaskRow") {
        GalleryState("normal / selected / overdue / completed") {
            Column {
                tasks.forEachIndexed { index, task ->
                    QhTaskRow(
                        task = task,
                        categories = categories,
                        projects = projects,
                        kanbanStatuses = emptyList(),
                        referenceDate = "2026-11-17",
                        onToggle = {},
                        onEdit = {},
                        onSkipInstance = null,
                        showDivider = index != tasks.lastIndex,
                        selected = data.tasks[index].state == "selected",
                    )
                }
            }
        }
        GalleryState("child / external") {
            Column {
                QhTaskRow(
                    task = tasks.first().copy(id = "gallery-child", parentId = "gallery-parent"),
                    categories = categories,
                    projects = projects,
                    kanbanStatuses = emptyList(),
                    referenceDate = "2026-11-17",
                    onToggle = {},
                    onEdit = {},
                    onSkipInstance = null,
                )
                QhTaskRow(
                    task = tasks.first().copy(
                        id = EXTERNAL_CALENDAR_ID_PREFIX + "gallery-external",
                        categoryId = "external",
                        projectId = "external",
                        note = data.tasks.first().note,
                    ),
                    categories = categories,
                    projects = projects,
                    kanbanStatuses = emptyList(),
                    referenceDate = "2026-11-17",
                    onToggle = {},
                    onEdit = {},
                    onSkipInstance = null,
                    showDivider = false,
                )
            }
        }
    }
}

@Composable
private fun GallerySectionHeaderBlock(data: GalleryData) {
    GalleryComponent("QhSectionHeader") {
        GalleryState("expanded / collapsed") {
            Column(verticalArrangement = Arrangement.spacedBy(QhSpacing.xs)) {
                QhSectionHeader(
                    title = data.section.title,
                    count = data.section.count,
                    accentColor = Green,
                    expanded = true,
                    onToggle = {},
                )
                QhSectionHeader(
                    title = data.section.title,
                    count = data.section.count,
                    accentColor = Green,
                    expanded = false,
                    onToggle = {},
                    hasRowsBelow = false,
                )
            }
        }
    }
}

@Composable
private fun GalleryEmptyStateBlock(data: GalleryData) {
    GalleryComponent("QhEmptyState") {
        GalleryState("empty / search-empty / error") {
            Box(Modifier.fillMaxWidth().height(190.dp)) {
                QhEmptyState(
                    title = data.empty.title,
                    body = data.empty.body,
                    icon = Icons.Filled.Inbox,
                )
            }
        }
    }
}

@Composable
private fun GalleryComponent(
    name: String,
    content: @Composable () -> Unit,
) {
    Column(verticalArrangement = Arrangement.spacedBy(QhSpacing.xs)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(name, color = Ink, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.Bold)
            Spacer(Modifier.width(QhSpacing.xs))
            Text("组件契约", color = Muted, style = MaterialTheme.typography.labelMedium)
        }
        Surface(
            modifier = Modifier.fillMaxWidth(),
            shape = RoundedCornerShape(18.dp),
            color = MaterialTheme.colorScheme.surface,
            tonalElevation = 0.dp,
        ) {
            Column(
                Modifier.padding(QhSpacing.sm),
                verticalArrangement = Arrangement.spacedBy(QhSpacing.sm),
            ) {
                content()
            }
        }
    }
}

@Composable
private fun GalleryState(
    label: String,
    content: @Composable () -> Unit,
) {
    Column(verticalArrangement = Arrangement.spacedBy(QhSpacing.xxs)) {
        Text(label, color = Muted, style = MaterialTheme.typography.labelMedium)
        content()
    }
}

@Composable
private fun GalleryHorizontal(content: @Composable () -> Unit) {
    Row(
        modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
        horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        content()
    }
}

private data class GalleryData(
    val buttons: GalleryButtons,
    val chips: GalleryChips,
    val fields: GalleryFields,
    val tasks: List<GalleryTask>,
    val empty: GalleryEmpty,
    val section: GallerySection,
    val dialog: GalleryDialog,
    val snackbar: GallerySnackbar,
) {
    companion object {
        fun from(json: JSONObject): GalleryData {
            val buttons = json.getJSONObject("buttons")
            val chips = json.getJSONObject("chips")
            val fields = json.getJSONObject("fields")
            val taskArray = json.getJSONArray("tasks")
            val empty = json.getJSONObject("empty")
            val section = json.getJSONObject("section")
            val dialog = json.getJSONObject("dialog")
            val snackbar = json.getJSONObject("snackbar")
            return GalleryData(
                buttons = GalleryButtons(
                    primary = buttons.getString("primary"),
                    secondary = buttons.getString("secondary"),
                    danger = buttons.getString("danger"),
                    text = buttons.getString("text"),
                    loading = buttons.getString("loading"),
                ),
                chips = GalleryChips(
                    filter = chips.getString("filter"),
                    category = chips.getString("category"),
                    tag = chips.getString("tag"),
                    priority = chips.getString("priority"),
                ),
                fields = GalleryFields(
                    title = fields.getString("title"),
                    placeholder = fields.getString("placeholder"),
                    note = fields.getString("note"),
                    error = fields.getString("error"),
                ),
                tasks = (0 until taskArray.length()).map { index ->
                    taskArray.getJSONObject(index).let { item ->
                        GalleryTask(
                            title = item.getString("title"),
                            note = item.getString("note"),
                            state = item.getString("state"),
                        )
                    }
                },
                empty = GalleryEmpty(
                    title = empty.getString("title"),
                    body = empty.getString("body"),
                ),
                section = GallerySection(
                    title = section.getString("title"),
                    count = section.getInt("count"),
                ),
                dialog = GalleryDialog(
                    title = dialog.getString("title"),
                    body = dialog.getString("body"),
                    confirm = dialog.getString("confirm"),
                    cancel = dialog.getString("cancel"),
                ),
                snackbar = GallerySnackbar(
                    message = snackbar.getString("message"),
                    action = snackbar.getString("action"),
                ),
            )
        }
    }
}

private data class GalleryButtons(
    val primary: String,
    val secondary: String,
    val danger: String,
    val text: String,
    val loading: String,
)

private data class GalleryChips(
    val filter: String,
    val category: String,
    val tag: String,
    val priority: String,
)

private data class GalleryFields(
    val title: String,
    val placeholder: String,
    val note: String,
    val error: String,
)

private data class GalleryTask(
    val title: String,
    val note: String,
    val state: String,
) {
    fun toTask(index: Int): Task {
        val today = LocalDate.of(2026, 11, 17)
        return Task(
            id = "gallery-task-$index",
            title = title,
            note = note,
            dueDate = when (state) {
                "overdue" -> today.minusDays(1).toString()
                else -> today.toString()
            },
            priority = when (state) {
                "overdue" -> TaskPriority.HIGH
                "selected" -> TaskPriority.MEDIUM
                else -> TaskPriority.NONE
            },
            categoryId = if (state == "completed") "life" else "work",
            completed = state == "completed",
        )
    }
}

private data class GalleryEmpty(val title: String, val body: String)
private data class GallerySection(val title: String, val count: Int)
private data class GalleryDialog(val title: String, val body: String, val confirm: String, val cancel: String)
private data class GallerySnackbar(val message: String, val action: String)

private fun loadGalleryData(context: Context): GalleryData {
    val text = context.assets.open("qh_gallery_data.json").bufferedReader().use { it.readText() }
    return GalleryData.from(JSONObject(text))
}
